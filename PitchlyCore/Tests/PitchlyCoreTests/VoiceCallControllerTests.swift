import Testing
@testable import PitchlyCore

@MainActor
@Test func fakeControllerStartActivatesThenEnds() async throws {
    let c = FakeVoiceCallController()
    var seen: [VoiceCallState] = []
    c.onState = { seen.append($0) }
    try await c.start(clientToken: "tok")
    #expect(seen == [.connecting, .active])
    #expect(c.lastToken == "tok")
    await c.end()
    #expect(seen == [.connecting, .active, .ended])
}

@MainActor
@Test func fakeControllerCanSimulateFailure() async throws {
    let c = FakeVoiceCallController()
    var seen: [VoiceCallState] = []
    c.onState = { seen.append($0) }
    try await c.start(clientToken: "t")
    c.emit(.failed)
    #expect(seen.last == .failed)
}

@MainActor
@Test func fakeControllerStartCanThrow() async {
    let c = FakeVoiceCallController()
    c.startError = true
    await #expect(throws: VoiceCallError.self) { try await c.start(clientToken: "t") }
}
