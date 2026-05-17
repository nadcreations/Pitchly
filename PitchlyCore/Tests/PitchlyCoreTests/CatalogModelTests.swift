import Testing
@testable import PitchlyCore

private func scn(_ id: String, _ stage: Stage, _ order: Int) -> Scenario {
    .init(id: id, slug: id, title: id, stage: stage, difficulty: .easy, description: "d", sortOrder: order)
}

@MainActor
@Test func catalogGroupsByStageSortedWithinGroup() async {
    let g = FakeSupabaseGateway()
    g.scenariosSeed = [ scn("b", .discovery, 2), scn("a", .discovery, 1), scn("c", .objection, 1) ]
    let m = CatalogModel(gateway: g)
    await m.load()
    guard case .loaded(let groups) = m.state else { Issue.record("not loaded"); return }
    #expect(groups.map(\.stage) == [.discovery, .objection])
    #expect(groups.first?.scenarios.map(\.id) == ["a", "b"])
}

@MainActor
@Test func catalogErrorState() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    let m = CatalogModel(gateway: g)
    await m.load()
    guard case .failed(let msg) = m.state else { Issue.record("expected failed"); return }
    #expect(msg == "Couldn't load scenarios. Pull to retry.")
}
