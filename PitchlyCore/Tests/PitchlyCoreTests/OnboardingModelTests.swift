import Testing
@testable import PitchlyCore

@MainActor
@Test func onboardingSavesProfile() async throws {
    let g = FakeSupabaseGateway()
    try await g.signInWithApple(idToken: "i", nonce: "n")
    let m = OnboardingModel(gateway: g)
    m.role = .coach
    m.dealValueRange = .midHigh
    try await m.save()
    let saved = try await g.loadProfile()
    #expect(saved?.role == .coach)
    #expect(saved?.typicalDealValue == DealValueRange.midHigh.midpoint)
}

@MainActor
@Test func onboardingSkipDealValue() async throws {
    let g = FakeSupabaseGateway()
    try await g.signInWithApple(idToken: "i", nonce: "n")
    let m = OnboardingModel(gateway: g)
    m.role = .setter
    m.dealValueRange = nil
    try await m.save()
    #expect(try await g.loadProfile()?.typicalDealValue == nil)
}
