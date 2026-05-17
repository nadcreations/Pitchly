import Testing
import Foundation
@testable import PitchlyCore

private struct StubTransport: HTTPTransport {
    let body: String
    let code: Int
    func send(_ request: URLRequest) async throws -> (Data, Int) { (Data(body.utf8), code) }
}
@MainActor
private func model(gateway: FakeSupabaseGateway, code: Int = 200,
                   controller: FakeVoiceCallController) -> LiveSessionModel {
    let api = StartSessionAPI(
        baseURL: URL(string: "https://x.functions.supabase.co")!,
        transport: StubTransport(body: #"{"sessionId":"sess1","clientToken":"ct"}"#, code: code))
    let scn = Scenario(id: "sc1", slug: "x", title: "T", stage: .discovery,
                       difficulty: .easy, description: "d", sortOrder: 1)
    return LiveSessionModel(scenario: scn, gateway: gateway, api: api, controller: controller)
}
@MainActor
private func gatewayWithPersona() -> FakeSupabaseGateway {
    let g = FakeSupabaseGateway()
    g.personasSeed = [Persona(id: "p1", scenarioID: "sc1", name: "Jordan",
                              voiceID: "v", systemPrompt: "BE", difficulty: .easy)]
    return g
}

@MainActor
@Test func beginReachesInCallThenEndScores() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let c = FakeVoiceCallController()
    let m = model(gateway: g, controller: c)
    await m.begin()
    #expect(m.phase == .inCall)
    await m.endCall()
    #expect(m.phase == .scoring("sess1"))
}

@MainActor
@Test func beginFailsWhenNoPersona() async {
    let g = FakeSupabaseGateway()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, controller: FakeVoiceCallController())
    await m.begin()
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func beginFailsOnStartSession401() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, code: 401, controller: FakeVoiceCallController())
    await m.begin()
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func controllerFailureMovesToFailed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let c = FakeVoiceCallController()
    let m = model(gateway: g, controller: c)
    await m.begin()
    c.emit(.failed)
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func softTargetTracksElapsed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, controller: FakeVoiceCallController())
    m.softTargetSeconds = 3
    await m.begin()
    m.advanceClock(seconds: 2); #expect(m.overSoftTarget == false)
    m.advanceClock(seconds: 1); #expect(m.overSoftTarget == true)
}
