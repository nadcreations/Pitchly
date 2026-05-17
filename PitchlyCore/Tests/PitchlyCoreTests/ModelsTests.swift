import Testing
import Foundation
@testable import PitchlyCore

private func decode<T: Decodable>(_ t: T.Type, _ s: String) throws -> T {
    try PitchlyJSON.decoder.decode(T.self, from: Data(s.utf8))
}

@Test func decodesScenario() throws {
    let s = try decode(Scenario.self, Fixtures.scenario)
    #expect(s.id == "sc1")
    #expect(s.stage == .discovery)
    #expect(s.difficulty == .easy)
    #expect(s.sortOrder == 1)
}

@Test func decodesPersona() throws {
    let p = try decode(Persona.self, Fixtures.persona)
    #expect(p.scenarioID == "sc1")
    #expect(p.voiceID == "voice_warm_male")
    #expect(p.systemPrompt == "BE JORDAN")
}

@Test func decodesScorecard() throws {
    let c = try decode(Scorecard.self, Fixtures.scorecard)
    #expect(c.overall == 72)
    #expect(c.letter == "C")
    #expect(c.dimensions.first?.key == "rapport")
    #expect(c.dimensions.first?.evidenceQuote == "hi")
    #expect(c.betterLines.first?.youSaid == "x")
    #expect(c.strengths.count == 2)
}

@Test func decodesProgressAndSession() throws {
    let pr = try decode(ProgressSummary.self, Fixtures.progress)
    #expect(pr.sessionsCompleted == 3)
    #expect(pr.avgOverall == 74)
    #expect(pr.perDimensionAvg["rapport"] == 70)
    let se = try decode(SessionSummary.self, Fixtures.session)
    #expect(se.status == .scored)
    #expect(se.durationSeconds == 240)
}

@Test func decodesNilOptionals() throws {
    let se = try decode(SessionSummary.self, Fixtures.sessionNoDuration)
    #expect(se.durationSeconds == nil)
    #expect(se.status == .scoring)
    let pr = try decode(ProgressSummary.self, Fixtures.progressNulls)
    #expect(pr.bestGrade == nil)
    #expect(pr.lastSessionAt == nil)
    #expect(pr.perDimensionAvg.isEmpty)
    #expect(pr.sessionsCompleted == 0)
}

@Test func decodesStartSessionResponse() throws {
    let r = try decode(StartSessionResponse.self, Fixtures.startSession)
    #expect(r.sessionId == "s9")
    #expect(r.clientToken == "tok")
}

@Test func profileEncodeRoundTrip() throws {
    let original = Profile(id: "u1", displayName: nil, role: .coach, typicalDealValue: 10000)
    let data = try PitchlyJSON.encoder.encode(original)
    let json = String(decoding: data, as: UTF8.self)
    #expect(json.contains("\"id\":\"u1\""))
    #expect(json.contains("\"role\":\"coach\""))
    #expect(json.contains("\"typical_deal_value\":10000"))
    let decoded = try PitchlyJSON.decoder.decode(Profile.self, from: data)
    #expect(decoded == original)

    let noDeal = Profile(id: "u2", role: .setter)
    let back = try PitchlyJSON.decoder.decode(
        Profile.self, from: PitchlyJSON.encoder.encode(noDeal))
    #expect(back == noDeal)
    #expect(back.typicalDealValue == nil)
}

@Test func stageTitles() {
    #expect(Stage.price_close.title == "Price & Close")
    #expect(Stage.follow_up.title == "Follow-up")
    #expect(Stage.objection.title == "Objection Handling")
}
