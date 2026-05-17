import SwiftUI
import PitchlyCore

struct CatalogView: View {
    let gateway: SupabaseGateway
    @State private var model: CatalogModel
    init(gateway: SupabaseGateway) {
        self.gateway = gateway
        _model = State(initialValue: CatalogModel(gateway: gateway))
    }
    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .loading: ProgressView()
                case .failed(let m): ContentUnavailableView(m, systemImage: "wifi.slash")
                case .loaded(let groups):
                    List {
                        ForEach(groups) { g in
                            Section(g.stage.title) {
                                ForEach(g.scenarios) { s in
                                    NavigationLink {
                                        ScenarioDetailView(scenario: s, gateway: gateway)
                                    } label: {
                                        VStack(alignment: .leading) {
                                            Text(s.title).font(.headline)
                                            Text(s.difficulty.rawValue.capitalized)
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Practice")
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }
}
