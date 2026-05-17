import SwiftUI
import PitchlyCore

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        NavigationStack {
            Form {
                Button("Sign out", role: .destructive) {
                    Task { try? await app.signOut() }
                }
            }.navigationTitle("Profile")
        }
    }
}
