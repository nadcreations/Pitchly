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
    #expect(m.phase == .failed("No prospect is configured for this scenario."))
}

@MainActor
@Test func beginFailsOnStartSession401() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, code: 401, controller: FakeVoiceCallController())
    await m.begin()
    #expect(m.phase == .failed("Couldn't start the call. Try again."))
}

@MainActor
@Test func controllerFailureMovesToFailed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let c = FakeVoiceCallController()
    let m = model(gateway: g, controller: c)
    await m.begin()
    c.emit(.failed)
    #expect(m.phase == .failed("The call dropped. Your progress wasn't scored."))
}

@MainActor
@Test func softTargetTracksElapsed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, controller: FakeVoiceCallController())
    m.softTargetSeconds = 3
    m.advanceClock(seconds: 2); #expect(m.overSoftTarget == false)
    m.advanceClock(seconds: 1); #expect(m.overSoftTarget == true)
}

/// Deterministic, MainActor-isolated clock gate. Each injected `sleep`
/// call suspends until the test releases exactly one tick. No wall clock.
@MainActor
private final class ClockGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func sleepOneTick() async {
        await withCheckedContinuation { waiters.append($0) }
    }
    /// Wait (bounded, no wall clock) until the clock task has parked a tick,
    /// release exactly one, then let the resumed MainActor clock iteration
    /// run `advanceClock()` and re-suspend. If no clock is running the wait
    /// times out and nothing is released.
    func releaseTick() async {
        for _ in 0..<64 where waiters.isEmpty { await Task.yield() }
        guard !waiters.isEmpty else { return }
        waiters.removeFirst().resume()
        for _ in 0..<16 { await Task.yield() }
    }
}

@MainActor
private func modelWithGatedClock(gateway: FakeSupabaseGateway,
                                 controller: FakeVoiceCallController,
                                 gate: ClockGate) -> LiveSessionModel {
    let api = StartSessionAPI(
        baseURL: URL(string: "https://x.functions.supabase.co")!,
        transport: StubTransport(body: #"{"sessionId":"sess1","clientToken":"ct"}"#, code: 200))
    let scn = Scenario(id: "sc1", slug: "x", title: "T", stage: .discovery,
                       difficulty: .easy, description: "d", sortOrder: 1)
    return LiveSessionModel(scenario: scn, gateway: gateway, api: api,
                            controller: controller,
                            sleep: { _ in await gate.sleepOneTick() })
}

@MainActor
@Test func clockDoesNotTickBeforeActive() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let gate = ClockGate()
    let c = FakeVoiceCallController()
    c.autoActivate = false   // stay in .connecting, never .active
    let m = modelWithGatedClock(gateway: g, controller: c, gate: gate)
    await m.begin()
    #expect(m.phase == .connecting)
    await gate.releaseTick()   // no clock running → nothing to release
    #expect(m.elapsed == 0)
}

@MainActor
@Test func clockTicksAfterActiveAndStopsAfterEnded() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let gate = ClockGate()
    let c = FakeVoiceCallController()   // autoActivate => .active on start
    let m = modelWithGatedClock(gateway: g, controller: c, gate: gate)
    await m.begin()
    #expect(m.phase == .inCall)
    #expect(m.elapsed == 0)
    await gate.releaseTick()
    #expect(m.elapsed == 1)
    await gate.releaseTick()
    #expect(m.elapsed == 2)
    // Ending the call stops the clock; further releases must not increment.
    await m.endCall()
    #expect(m.phase == .scoring("sess1"))
    let frozen = m.elapsed
    await gate.releaseTick()
    await gate.releaseTick()
    #expect(m.elapsed == frozen)
}
