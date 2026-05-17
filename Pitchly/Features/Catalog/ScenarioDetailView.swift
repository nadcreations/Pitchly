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
            Button { } label: { Text("Start Practice (Plan 2b)").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).disabled(true)
        }.padding().navigationTitle("Scenario")
    }
}
