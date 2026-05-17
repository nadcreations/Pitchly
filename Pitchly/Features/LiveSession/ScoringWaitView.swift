import SwiftUI
import PitchlyCore

struct ScoringWaitView: View {
    let sessionID: String
    let gateway: SupabaseGateway
    @State private var model: ScoringWaitModel?

    var body: some View {
        Group {
            switch model?.outcome {
            case .some(.scored(let id)):
                ScorecardView(sessionID: id, gateway: gateway)
            case .some(.abandoned):
                ContentUnavailableView("That call was too short to score.",
                                       systemImage: "clock.badge.xmark")
            case .some(.failed):
                ContentUnavailableView("Scoring failed. Try another session.",
                                       systemImage: "exclamationmark.triangle")
            case .some(.timedOut):
                ContentUnavailableView("Still scoring — check Progress shortly.",
                                       systemImage: "hourglass")
            default:
                VStack(spacing: 16) { ProgressView(); Text("Analyzing your call…") }
            }
        }
        .task {
            guard model == nil else { return }
            let m = ScoringWaitModel(sessionID: sessionID, gateway: gateway)
            model = m
            await m.run()
        }
    }
}
