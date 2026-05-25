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
        if gateway.currentUserID == nil {
            // SiwA bypassed: auto-sign-in anonymously so the user lands
            // straight in onboarding/ready. If this fails (e.g. Supabase
            // anonymous provider disabled, network down) surface .signedOut
            // so the UI can show a retry path.
            do { try await gateway.signInAnonymously() }
            catch { phase = .signedOut; return }
        }
        let profile = try? await gateway.loadProfile()
        phase = (profile == nil) ? .needsOnboarding : .ready
    }

    public func retrySignIn() async {
        phase = .loading
        await refreshPhase()
    }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        try await gateway.signInWithApple(idToken: idToken, nonce: nonce)
        await refreshPhase()
    }

    public func signOut() async throws {
        try await gateway.signOut()
        // Set terminal state directly rather than re-running refreshPhase,
        // which would auto-sign-in again (auto-anonymous-sign-in semantic).
        phase = .signedOut
    }
}
