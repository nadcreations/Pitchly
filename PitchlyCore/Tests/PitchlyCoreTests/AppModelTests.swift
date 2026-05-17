import Testing
@testable import PitchlyCore

@MainActor
@Test func bootstrapSignedOut() async {
    let g = FakeSupabaseGateway()
    let m = AppModel(gateway: g)
    await m.bootstrap()
    #expect(m.phase == .signedOut)
}

@MainActor
@Test func signInThenNeedsOnboardingThenReady() async throws {
    let g = FakeSupabaseGateway()
    let m = AppModel(gateway: g)
    try await m.signInWithApple(idToken: "id", nonce: "n")
    #expect(m.phase == .needsOnboarding)
    var p = Profile(id: "fake-user")
    p.role = .closer
    try await g.saveProfile(p)
    await m.refreshPhase()
    #expect(m.phase == .ready)
    try await m.signOut()
    #expect(m.phase == .signedOut)
}
