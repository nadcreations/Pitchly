import Testing
import Foundation
@testable import PitchlyCore

private func decode<T: Decodable>(_ t: T.Type, _ s: String) throws -> T {
    try PitchlyJSON.decoder.decode(T.self, from: Data(s.utf8))
}

@Test func decodesScenario() throws {
    let s = try decode(Scenario.self, Fixtures.scenario)
    #expect(s.id == "sc1"); #expect(s.stage == .discovery)
    #expect(s.difficulty == .easy); #expect(s.sortOrder == 1)
}

@Test func decodesPersona() throws {
    let p = try decode(Persona.self, Fixtures.persona)
    #expect(p.scenarioID == "sc1"); #expect(p.voiceID == "voice_warm_male")
    #expect(p.systemPrompt == "BE JORDAN")
}

@Test func decodesScorecard() throws {
    let c = try decode(Scorecard.self, Fixtures.scorecard)
    #expect(c.overall == 72); #expect(c.letter == "C")
    #expect(c.dimensions.first?.key == "rapport")
    #expect(c.dimensions.first?.evidenceQuote == "hi")
    #expect(c.betterLines.first?.youSaid == "x")
    #expect(c.strengths.count == 2)
}

@Test func decodesProgressAndSession() throws {
    let pr = try decode(ProgressSummary.self, Fixtures.progress)
    #expect(pr.sessionsCompleted == 3); #expect(pr.avgOverall == 74)
    #expect(pr.perDimensionAvg["rapport"] == 70)
    let se = try decode(SessionSummary.self, Fixtures.session)
    #expect(se.status == .scored); #expect(se.durationSeconds == 240)
}
