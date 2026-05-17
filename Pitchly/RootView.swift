import SwiftUI
import PitchlyCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Text("Pitchly").task { await app.bootstrap() }
    }
}
