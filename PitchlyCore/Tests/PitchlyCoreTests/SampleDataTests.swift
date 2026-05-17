import Testing
import Foundation
@testable import PitchlyCore

@Test func sampleDataHasEnoughScenarios() {
    #expect(SampleData.scenarios.count >= 4)
}

@Test func sampleDataSpansAtLeastTwoStages() {
    let stages = Set(SampleData.scenarios.map { $0.stage })
    #expect(stages.count >= 2)
}

@Test func seededFakeReturnsAtLeastFourScenarios() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let scenarios = try await g.fetchScenarios()
    #expect(scenarios.count >= 4)
}

@Test func everySampleScenarioHasAPersona() async throws {
    let g = SampleData.makeSeededFakeGateway()
    for scenario in SampleData.scenarios {
        let personas = try await g.fetchPersonas(scenarioID: scenario.id)
        #expect(personas.count >= 1)
    }
}

@Test func seededFakeResolvesToScoredStatus() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let status = try await g.fetchSessionStatus("sample-session")
    #expect(status == .scored)
}

@Test func seededFakeReturnsTheSampleScorecard() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let card = try await g.fetchScorecard(sessionID: SampleData.scorecard.sessionID)
    #expect(card?.letter == "B+")
    #expect((card?.strengths.count ?? 0) >= 2)
    #expect((card?.betterLines.count ?? 0) >= 2)
}

// MARK: - Offline wiring tests (C1 fix)

@Test func fakeStartSessionAPIReturnsCorrectSessionID() async throws {
    let api = SampleData.fakeStartSessionAPI
    let r = try await api.startSession(personaID: "p", accessToken: "t")
    #expect(r.sessionId == SampleData.sessionID)
}

@Test func fakeStartSessionAPIReturnsNonEmptyClientToken() async throws {
    let api = SampleData.fakeStartSessionAPI
    let r = try await api.startSession(personaID: "p", accessToken: "t")
    #expect(!r.clientToken.isEmpty)
}

@Test func seededFakeGatewayResolvesToScoredStatus() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let st = try await g.fetchSessionStatus(SampleData.sessionID)
    #expect(st == .scored)
}

@Test func seededFakeGatewayReturnsScorecardForSessionID() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let sc = try await g.fetchScorecard(sessionID: SampleData.sessionID)
    #expect(sc != nil)
    #expect(sc?.sessionID == SampleData.sessionID)
}

@Test func seededFakeGatewayAccessTokenDoesNotThrow() async throws {
    let g = SampleData.makeSeededFakeGateway()
    let token = try await g.currentAccessToken()
    #expect(!token.isEmpty)
}

@Test func sampleDataSessionIDMatchesScorecardSessionID() {
    #expect(SampleData.scorecard.sessionID == SampleData.sessionID)
}
