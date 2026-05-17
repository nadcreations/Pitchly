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
@Test func abandonedAndFailedTerminate() async {
    let g1 = FakeSupabaseGateway(); g1.sessionStatusQueue = [.abandoned]
    let m1 = wait(g1); await m1.run(); #expect(m1.outcome == .abandoned)
    let g2 = FakeSupabaseGateway(); g2.sessionStatusQueue = [.failed]
    let m2 = wait(g2); await m2.run(); #expect(m2.outcome == .failed)
}

@MainActor
@Test func timesOutWhenNeverScored() async {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring]
    let m = wait(g, maxWaitSeconds: 4)
    await m.run()
    #expect(m.outcome == .timedOut)
}
