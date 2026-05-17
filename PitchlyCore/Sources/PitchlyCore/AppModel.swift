import Foundation
import Observation

@MainActor
@Observable
public final class AppModel {
    public enum Phase: Equatable { case loading, signedOut, needsOnboarding, ready }
    public private(set) var phase: Phase = .loading
    public let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func bootstrap() async { await refreshPhase() }

    public func refreshPhase() async {
        guard gateway.currentUserID != nil else { phase = .signedOut; return }
        let profile = try? await gateway.loadProfile()
        phase = (profile == nil) ? .needsOnboarding : .ready
    }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        try await gateway.signInWithApple(idToken: idToken, nonce: nonce)
        await refreshPhase()
    }

    public func signOut() async throws {
        try await gateway.signOut()
        await refreshPhase()
    }
}
