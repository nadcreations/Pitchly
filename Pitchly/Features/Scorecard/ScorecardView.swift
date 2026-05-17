import SwiftUI
import PitchlyCore

struct ScorecardView: View {
    let sessionID: String
    @State private var model: ScorecardModel
    init(sessionID: String, gateway: SupabaseGateway) {
        self.sessionID = sessionID
        _model = State(initialValue: ScorecardModel(gateway: gateway, sessionID: sessionID))
    }
    var body: some View {
        Group {
            switch model.state {
            case .loading: ProgressView()
            case .failed(let m): ContentUnavailableView(m, systemImage: "clock")
            case .loaded(let c):
                List {
                    Section {
                        HStack {
                            Text(c.letter).font(.system(size: 48, weight: .bold))
                            VStack(alignment: .leading) {
                                Text("\(c.overall)/100").font(.title3.bold())
                                Text(c.summary).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Section("Dimensions") {
                        ForEach(c.dimensions) { d in
                            VStack(alignment: .leading) {
                                HStack { Text(d.label); Spacer(); Text("\(d.score)") }
                                ProgressView(value: Double(d.score), total: 100)
                            }
                        }
                    }
                    Section("Strengths") { ForEach(c.strengths, id: \.self) { Text($0) } }
                    Section("Gaps") { ForEach(c.gaps, id: \.self) { Text($0) } }
                    Section("Say this instead") {
                        ForEach(Array(c.betterLines.enumerated()), id: \.offset) { _, b in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("You said: \(b.youSaid)").font(.footnote).foregroundStyle(.secondary)
                                Text("Try: \(b.suggested)").font(.subheadline.bold())
                                Text(b.why).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Scorecard").task { await model.load() }
    }
}
