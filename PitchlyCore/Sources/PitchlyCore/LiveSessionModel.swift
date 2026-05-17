import Foundation
import Observation

@MainActor
@Observable
public final class LiveSessionModel {
    public enum Phase: Equatable {
        case idle, starting, connecting, inCall, ending, scoring(String), failed(String)
    }
    public private(set) var phase: Phase = .idle
    public private(set) var elapsed: Int = 0
    public var softTargetSeconds = 480
    public var overSoftTarget: Bool { elapsed >= softTargetSeconds }

    private let scenario: Scenario
    private let gateway: SupabaseGateway
    private let api: StartSessionAPI
    private let controller: VoiceCallController
    private var sessionID: String?

    public init(scenario: Scenario, gateway: SupabaseGateway,
                api: StartSessionAPI, controller: VoiceCallController) {
        self.scenario = scenario
        self.gateway = gateway
        self.api = api
        self.controller = controller
    }

    public func begin() async {
        phase = .starting
        do {
            let personas = try await gateway.fetchPersonas(scenarioID: scenario.id)
            guard let persona = personas.first else {
                phase = .failed("No prospect is configured for this scenario."); return
            }
            let token = try await gateway.currentAccessToken()
            let resp = try await api.startSession(personaID: persona.id, accessToken: token)
            sessionID = resp.sessionId
            controller.onState = { [weak self] state in self?.handle(state) }
            phase = .connecting
            try await controller.start(clientToken: resp.clientToken)
        } catch {
            phase = .failed("Couldn't start the call. Try again.")
        }
    }

    private func handle(_ state: VoiceCallState) {
        switch state {
        case .connecting: if phase != .inCall { phase = .connecting }
        case .active: phase = .inCall
        case .ended: phase = sessionID.map(Phase.scoring) ?? .failed("Call ended unexpectedly.")
        case .failed: phase = .failed("The call dropped. Your progress wasn't scored.")
        }
    }

    public func endCall() async {
        guard case .inCall = phase else { await controller.end(); return }
        phase = .ending
        await controller.end()
        if case .ending = phase, let id = sessionID { phase = .scoring(id) }
    }

    /// Production drives this from a 1-second Task; tests call it directly.
    public func advanceClock(seconds: Int = 1) { elapsed += max(0, seconds) }
}
