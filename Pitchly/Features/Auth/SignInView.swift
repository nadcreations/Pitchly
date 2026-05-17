import SwiftUI
import AuthenticationServices
import PitchlyCore

struct SignInView: View {
    @Environment(AppModel.self) private var app
    @State private var error: String?
    @State private var currentNonce = AppleSignIn.makeNonce()
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Pitchly").font(.largeTitle.bold())
            Text("Practice high-ticket closing. Get scored. Improve.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            SignInWithAppleButton(.signIn) { req in
                req.requestedScopes = [.fullName]
                req.nonce = AppleSignIn.sha256(currentNonce)
            } onCompletion: { result in
                Task { await handle(result) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }.padding(32)
    }
    private func handle(_ result: Result<ASAuthorization, Error>) async {
        guard case .success(let auth) = result,
              let cred = auth.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken,
              let token = String(data: tokenData, encoding: .utf8) else {
            error = "Sign in failed. Try again."; return
        }
        do { try await app.signInWithApple(idToken: token, nonce: currentNonce) }
        catch { self.error = "Sign in failed. Try again." }
    }
}
