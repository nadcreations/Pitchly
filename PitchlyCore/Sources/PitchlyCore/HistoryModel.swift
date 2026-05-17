import Foundation
import Observation

public struct HistoryData: Equatable {
    public let sessions: [SessionSummary]
    public let progress: ProgressSummary?
}

@MainActor
@Observable
public final class HistoryModel {
    public enum State: Equatable { case loading, loaded(HistoryData), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func load() async {
        state = .loading
        do {
            async let sessions = gateway.fetchHistory()
            async let progress = gateway.fetchProgress()
            let data = HistoryData(sessions: try await sessions, progress: try await progress)
            state = .loaded(data)
        } catch {
            state = .failed("Couldn't load your history.")
        }
    }
}
