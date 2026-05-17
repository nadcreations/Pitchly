import Testing
import Foundation
@testable import PitchlyCore

@MainActor
@Test func scorecardLoads() async throws {
    let g = FakeSupabaseGateway()
    let sc = try PitchlyJSON.decoder.decode(Scorecard.self, from: Data(Fixtures.scorecard.utf8))
    g.scorecardSeed = ["s1": sc]
    let m = ScorecardModel(gateway: g, sessionID: "s1")
    await m.load()
    guard case .loaded(let card) = m.state else { Issue.record("not loaded"); return }
    #expect(card.overall == 72)
}

@MainActor
@Test func scorecardMissingIsFailed() async {
    let g = FakeSupabaseGateway()
    let m = ScorecardModel(gateway: g, sessionID: "nope")
    await m.load()
    guard case .failed(let msg) = m.state else { Issue.record("expected failed"); return }
    #expect(msg == "Scorecard not ready yet.")
}

@MainActor
@Test func scorecardThrowIsFailed() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    let m = ScorecardModel(gateway: g, sessionID: "s1")
    await m.load()
    guard case .failed(let msg) = m.state else { Issue.record("expected failed"); return }
    #expect(msg == "Couldn't load this scorecard.")
}
