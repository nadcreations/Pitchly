import SwiftUI
import PitchlyCore

struct LiveSessionView: View {
    let scenario: Scenario
    let gateway: SupabaseGateway
    @Environment(\.liveDeps) private var deps
    @Environment(\.dismiss) private var dismiss
    @State private var model: LiveSessionModel?

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            switch model?.phase {
            case .some(.scoring(let sessionID)):
                ScoringWaitView(sessionID: sessionID, gateway: gateway)
            case .some(.failed(let msg)):
                ContentUnavailableView(msg, systemImage: "phone.down")
                Button("Done") { dismiss() }
            default:
                Text(scenario.title).font(.title2.bold())
                Text(stateLabel).foregroundStyle(.secondary)
                if let m = model, case .inCall = m.phase {
                    Text(timeString(m.elapsed)).font(.system(.largeTitle, design: .monospaced))
                    if m.overSoftTarget {
                        Text("You can wrap up when ready").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(role: .destructive) {
                    Task { await model?.endCall() }
                } label: { Text("End Call").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding(28)
        .navigationTitle("Practice")
        .task {
            guard model == nil else { return }
            let m = LiveSessionModel(scenario: scenario, gateway: gateway,
                                     api: deps.api, controller: deps.makeController())
            model = m
            await m.begin()
        }
    }
    private var stateLabel: String {
        switch model?.phase {
        case .some(.starting), .some(.connecting), .none: "Connecting…"
        case .some(.inCall): "Listening — speak naturally. You can interrupt."
        case .some(.ending): "Ending…"
        default: ""
        }
    }
    private func timeString(_ s: Int) -> String { String(format: "%02d:%02d", s / 60, s % 60) }
}
