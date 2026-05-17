import Foundation
import Observation

@MainActor
@Observable
public final class ScoringWaitModel {
    public enum Outcome: Equatable { case waiting, scored(String), abandoned, failed, timedOut }
    public private(set) var outcome: Outcome = .waiting

    private let sessionID: String
    private let gateway: SupabaseGateway
    private let pollEverySeconds: Int
    private let maxWaitSeconds: Int
    private let sleep: @Sendable (Int) async -> Void

    public init(sessionID: String, gateway: SupabaseGateway,
                pollEverySeconds: Int = 2, maxWaitSeconds: Int = 120,
                sleep: @escaping @Sendable (Int) async -> Void
                    = { try? await Task.sleep(for: .seconds($0)) }) {
        self.sessionID = sessionID
        self.gateway = gateway
        self.pollEverySeconds = pollEverySeconds
        self.maxWaitSeconds = maxWaitSeconds
        self.sleep = sleep
    }

    public func run() async {
        var waited = 0
        while true {
            // Gateway errors are treated as still-scoring; the loop will time out naturally.
            let status = (try? await gateway.fetchSessionStatus(sessionID)) ?? .scoring
            switch status {
            case .scored: outcome = .scored(sessionID); return
            case .abandoned: outcome = .abandoned; return
            case .failed: outcome = .failed; return
            default:
                if waited >= maxWaitSeconds { outcome = .timedOut; return }
                await sleep(pollEverySeconds)
                waited += pollEverySeconds
            }
        }
    }
}
