import SwiftUI
import PitchlyCore

struct HistoryView: View {
    let gateway: SupabaseGateway
    @State private var model: HistoryModel
    init(gateway: SupabaseGateway) {
        self.gateway = gateway
        _model = State(initialValue: HistoryModel(gateway: gateway))
    }
    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .loading: ProgressView()
                case .failed(let m): ContentUnavailableView(m, systemImage: "tray")
                case .loaded(let data):
                    List {
                        if let p = data.progress {
                            Section("Progress") {
                                LabeledContent("Sessions", value: "\(p.sessionsCompleted)")
                                LabeledContent("Average", value: "\(p.avgOverall) (\(Grade.letter(for: p.avgOverall)))")
                                if let best = p.bestGrade { LabeledContent("Best", value: best) }
                            }
                        }
                        Section("Sessions") {
                            if data.sessions.isEmpty {
                                Text("No sessions yet.").foregroundStyle(.secondary)
                            }
                            ForEach(data.sessions) { s in
                                NavigationLink(value: s.id) {
                                    HStack {
                                        Text(s.createdAt, style: .date)
                                        Spacer()
                                        Text(s.status.rawValue).font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Progress")
            .navigationDestination(for: String.self) { ScorecardView(sessionID: $0, gateway: gateway) }
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }
}
