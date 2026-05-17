import SwiftUI
import PitchlyCore

struct MainTabView: View {
    let gateway: SupabaseGateway
    var body: some View {
        TabView {
            CatalogView(gateway: gateway).tabItem { Label("Practice", systemImage: "mic") }
            HistoryView(gateway: gateway).tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
            ProfileView().tabItem { Label("Profile", systemImage: "person") }
        }
    }
}
