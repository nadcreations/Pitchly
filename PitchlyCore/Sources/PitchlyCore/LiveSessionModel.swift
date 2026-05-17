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
    private var clockTask: Task<Void, Never>?
    private let sleep: @Sendable (Int) async -> Void

    public init(scenario: Scenario, gateway: SupabaseGateway,
                api: StartSessionAPI, controller: VoiceCallController,
                sleep: @escaping @Sendable (Int) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.scenario = scenario
        self.gateway = gateway
        self.api = api
        self.controller = controller
        self.sleep = sleep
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
            // A session row may have been created server-side before this
            // failure. Best-effort tear down the controller; the backend
            // reaper is the authority for sweeping stale created/in_progress
            // sessions (no Vapi webhook fires when the call never started).
            await controller.end()
            stopClock()
            if let e = error as? VoiceCallError, e == .micPermissionDenied {
                phase = .failed("Microphone access is needed for live practice. Enable it in Settings › Pitchly.")
            } else {
                phase = .failed("Couldn't start the call. Try again.")
            }
        }
    }

    private func handle(_ state: VoiceCallState) {
        if case .failed = phase { return }   // terminal: don't let a late event override
        switch state {
        case .connecting: if phase != .inCall { phase = .connecting }
        case .active: phase = .inCall; startClock()
        case .ended: stopClock(); phase = sessionID.map(Phase.scoring) ?? .failed("Call ended unexpectedly.")
        case .failed: stopClock(); phase = .failed("The call dropped. Your progress wasn't scored.")
        }
    }

    public func endCall() async {
        guard case .inCall = phase else {
            // Deliberate cancel before the call connected — not an error.
            phase = .failed("Call cancelled before it connected.")
            stopClock()
            await controller.end()
            return
        }
        phase = .ending
        stopClock()
        await controller.end()
        if case .ending = phase, let id = sessionID { phase = .scoring(id) }
    }

    /// Production drives this from a 1-second Task; tests call it directly.
    public func advanceClock(seconds: Int = 1) { elapsed += max(0, seconds) }

    private func startClock() {
        clockTask?.cancel()
        elapsed = 0
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let s = self else { break }
                await s.sleep(1)
                guard !Task.isCancelled, let s2 = self else { break }
                s2.advanceClock()
            }
        }
    }
    private func stopClock() { clockTask?.cancel(); clockTask = nil }
}
