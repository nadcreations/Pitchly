import Testing
import Foundation
@testable import PitchlyCore

@MainActor
@Test func historyLoadsSessionsAndTrend() async throws {
    let g = FakeSupabaseGateway()
    let d = Date(timeIntervalSince1970: 0)
    g.historySeed = [
        .init(id: "s1", scenarioID: "sc1", personaID: "p1", status: .scored, durationSeconds: 100, createdAt: d),
        .init(id: "s2", scenarioID: "sc1", personaID: "p1", status: .scoring, durationSeconds: nil, createdAt: d),
    ]
    g.progressSeed = .init(sessionsCompleted: 2, avgOverall: 71, perDimensionAvg: ["rapport": 70],
                           bestGrade: "C", lastSessionAt: d)
    let m = HistoryModel(gateway: g)
    await m.load()
    guard case .loaded(let data) = m.state else { Issue.record("not loaded"); return }
    #expect(data.sessions.count == 2)
    #expect(data.progress?.avgOverall == 71)
}

@MainActor
@Test func historyError() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    let m = HistoryModel(gateway: g)
    await m.load()
    guard case .failed(let msg) = m.state else { Issue.record("expected failed"); return }
    #expect(msg == "Couldn't load your history.")
}
