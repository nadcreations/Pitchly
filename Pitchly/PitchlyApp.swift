import SwiftUI
import SwiftData
import PitchlyCore

@main
struct PitchlyApp: App {
    @State private var app: AppModel
    let container: ModelContainer
    let liveDeps: LiveDeps

    init() {
        func infoString(_ key: String) -> String {
            let v = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
            return v.contains("REPLACE") ? "" : v
        }
        let dict: [String: String] = [
            "SUPABASE_URL": infoString("SUPABASE_URL"),
            "SUPABASE_ANON_KEY": infoString("SUPABASE_ANON_KEY"),
            "FUNCTIONS_BASE_URL": infoString("FUNCTIONS_BASE_URL"),
        ]
        let gateway: SupabaseGateway
        if let config = try? PitchlyConfig(dict: dict) {
            gateway = SupabaseGatewayLive(config: config)
        } else {
            gateway = SampleData.makeSeededFakeGateway()
        }
        let functionsBase = (try? PitchlyConfig(dict: dict))?.functionsBaseURL
            ?? URL(string: "https://invalid.local")!
        let useFake = (try? PitchlyConfig(dict: dict)) == nil
        let liveAPI: StartSessionAPI = useFake
            ? SampleData.fakeStartSessionAPI
            : StartSessionAPI(baseURL: functionsBase, transport: URLSessionTransport())
        liveDeps = LiveDeps(
            api: liveAPI,
            makeController: { useFake ? FakeVoiceCallController() as VoiceCallController : VapiVoiceCallController() as VoiceCallController })
        _app = State(initialValue: AppModel(gateway: gateway))
        container = try! ModelContainer(
            for: CachedScenario.self,
            configurations: ModelConfiguration())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.liveDeps, liveDeps)
        }
        .modelContainer(container)
    }
}
