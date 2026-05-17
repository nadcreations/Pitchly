import Testing
@testable import PitchlyCore

@Test func fakeSessionStatusQueuePopsThenRepeatsLast() async throws {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring, .scoring, .scored]
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
    #expect(try await g.fetchSessionStatus("s1") == .scored)
    #expect(try await g.fetchSessionStatus("s1") == .scored)
}

@Test func fakeSessionStatusDefaultsScoring() async throws {
    let g = FakeSupabaseGateway()
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
}

@Test func fakeSessionStatusErrorInjection() async {
    let g = FakeSupabaseGateway()
    g.errorNext = true
    await #expect(throws: Error.self) { _ = try await g.fetchSessionStatus("s1") }
}
