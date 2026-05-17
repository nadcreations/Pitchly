import SwiftUI
import PitchlyCore

struct ScenarioDetailView: View {
    let scenario: Scenario
    let gateway: SupabaseGateway
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(scenario.title).font(.title2.bold())
            Text(scenario.description).foregroundStyle(.secondary)
            Label(scenario.stage.title, systemImage: "target")
            Label(scenario.difficulty.rawValue.capitalized, systemImage: "chart.bar")
            Spacer()
            NavigationLink {
                LiveSessionView(scenario: scenario, gateway: gateway)
            } label: {
                Text("Start Practice").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }.padding().navigationTitle("Scenario")
    }
}
