import SwiftUI
import PitchlyCore

struct LiveDeps {
    let api: StartSessionAPI
    let makeController: @MainActor () -> VoiceCallController
}

private struct LiveDepsKey: EnvironmentKey {
    static let defaultValue = LiveDeps(
        api: StartSessionAPI(baseURL: URL(string: "https://invalid.local")!,
                             transport: URLSessionTransport()),
        makeController: { FakeVoiceCallController() })
}
extension EnvironmentValues {
    var liveDeps: LiveDeps {
        get { self[LiveDepsKey.self] } set { self[LiveDepsKey.self] = newValue }
    }
}
