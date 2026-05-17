import SwiftUI
import PitchlyCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Group {
            switch app.phase {
            case .loading: ProgressView()
            case .signedOut: SignInView()
            case .needsOnboarding: NavigationStack { OnboardingView(gateway: app.gateway) }
            case .ready: MainTabView(gateway: app.gateway)
            }
        }.task { await app.bootstrap() }
    }
}
