import Foundation
import Observation

public struct StageGroup: Equatable, Identifiable {
    public var id: String { stage.rawValue }
    public let stage: Stage
    public let scenarios: [Scenario]
}

@MainActor
@Observable
public final class CatalogModel {
    public enum State: Equatable { case loading, loaded([StageGroup]), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func load() async {
        state = .loading
        do {
            let scenarios = try await gateway.fetchScenarios()
            let groups: [StageGroup] = Stage.allCases.compactMap { stage in
                let items = scenarios.filter { $0.stage == stage }
                    .sorted { $0.sortOrder < $1.sortOrder }
                return items.isEmpty ? nil : StageGroup(stage: stage, scenarios: items)
            }
            state = .loaded(groups)
        } catch {
            state = .failed("Couldn't load scenarios. Pull to retry.")
        }
    }
}
