import SwiftUI
import PitchlyCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Group {
            switch app.phase {
            case .loading:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Starting Pitchly…").font(.footnote).foregroundStyle(.secondary)
                }
            case .signedOut:
                // SiwA is bypassed for now; show a retry path when the
                // auto-anonymous-sign-in fails (typically: Supabase anonymous
                // provider not yet enabled in the dashboard, or no network).
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle).foregroundStyle(.secondary)
                    Text("Couldn't connect to Pitchly").font(.headline)
                    Text("Check your connection and try again.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Retry") { Task { await app.retrySignIn() } }
                        .buttonStyle(.borderedProminent)
                }.padding(32)
            case .needsOnboarding: NavigationStack { OnboardingView(gateway: app.gateway) }
            case .ready: MainTabView(gateway: app.gateway)
            }
        }.task { await app.bootstrap() }
    }
}
