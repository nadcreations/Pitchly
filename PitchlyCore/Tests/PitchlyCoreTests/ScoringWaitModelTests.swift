import Testing
@testable import PitchlyCore

@MainActor
private func wait(_ g: FakeSupabaseGateway, maxWaitSeconds: Int = 120) -> ScoringWaitModel {
    ScoringWaitModel(sessionID: "s1", gateway: g,
                     pollEverySeconds: 2, maxWaitSeconds: maxWaitSeconds,
                     sleep: { _ in })
}

@MainActor
@Test func scoresAfterPolling() async {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring, .scoring, .scored]
    let m = wait(g)
    await m.run()
    #expect(m.outcome == .scored("s1"))
}

@MainActor
@Test func abandonedTerminates() async {
    let g = FakeSupabaseGateway(); g.sessionStatusQueue = [.abandoned]
    let m = wait(g)
    await m.run()
    #expect(m.outcome == .abandoned)
}

@MainActor
@Test func failedTerminates() async {
    let g = FakeSupabaseGateway(); g.sessionStatusQueue = [.failed]
    let m = wait(g)
    await m.run()
    #expect(m.outcome == .failed)
}

@MainActor
@Test func timesOutWhenNeverScored() async {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring]
    let m = wait(g, maxWaitSeconds: 4)
    await m.run()
    #expect(m.outcome == .timedOut)
}
