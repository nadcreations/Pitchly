import Testing
import SwiftData
@testable import PitchlyCore

@MainActor
@Test func cacheReplacesAndReadsScenarios() throws {
    let container = try ModelContainer(
        for: CachedScenario.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let store = CacheStore(context: container.mainContext)
    let s = Scenario(id: "sc1", slug: "x", title: "T", stage: .discovery,
                     difficulty: .easy, description: "d", sortOrder: 1)
    store.replaceScenarios([s])
    #expect(store.scenarios().map(\.id) == ["sc1"])
    store.replaceScenarios([])
    #expect(store.scenarios().isEmpty)
}
