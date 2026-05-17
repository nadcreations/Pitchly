import Foundation
import Observation

@MainActor
@Observable
public final class ScorecardModel {
    public enum State: Equatable { case loading, loaded(Scorecard), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway
    private let sessionID: String

    public init(
        gateway: SupabaseGateway,
        sessionID: String
    ) {
        self.gateway = gateway
        self.sessionID = sessionID
    }

    public func load() async {
        state = .loading
        do {
            if let card = try await gateway.fetchScorecard(sessionID: sessionID) {
                state = .loaded(card)
            } else {
                state = .failed("Scorecard not ready yet.")
            }
        } catch {
            state = .failed("Couldn't load this scorecard.")
        }
    }
}
