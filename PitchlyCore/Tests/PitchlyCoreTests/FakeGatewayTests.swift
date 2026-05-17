import Testing
@testable import PitchlyCore

@Test func fakeGatewaySignInAndProfile() async throws {
    let g = FakeSupabaseGateway()
    #expect(g.currentUserID == nil)
    try await g.signInWithApple(idToken: "id", nonce: "n")
    #expect(g.currentUserID == "fake-user")
    #expect(try await g.loadProfile() == nil)
    var p = Profile(id: "fake-user")
    p.role = .coach
    try await g.saveProfile(p)
    #expect(try await g.loadProfile()?.role == .coach)
    let tok = try await g.currentAccessToken()
    #expect(!tok.isEmpty)
    try await g.signOut()
    #expect(g.currentUserID == nil)
}

@Test func fakeGatewaySeededReads() async throws {
    let g = FakeSupabaseGateway()
    g.scenariosSeed = [ .init(id: "sc1", slug: "x", title: "T", stage: .discovery,
                              difficulty: .easy, description: "d", sortOrder: 1) ]
    let s = try await g.fetchScenarios()
    #expect(s.count == 1)
    g.errorNext = true
    await #expect(throws: Error.self) { _ = try await g.fetchScenarios() }
}
