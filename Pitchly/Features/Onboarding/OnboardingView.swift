import SwiftUI
import PitchlyCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var model: OnboardingModel
    init(gateway: SupabaseGateway) { _model = State(initialValue: OnboardingModel(gateway: gateway)) }
    var body: some View {
        @Bindable var model = model
        return Form {
            Section("Your role") {
                Picker("Role", selection: $model.role) {
                    ForEach(RoleType.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }.pickerStyle(.inline)
            }
            Section("Typical deal value (optional)") {
                Picker("Deal value", selection: $model.dealValueRange) {
                    Text("Skip").tag(DealValueRange?.none)
                    ForEach(DealValueRange.allCases) { Text($0.label).tag(Optional($0)) }
                }.pickerStyle(.inline)
            }
            Button(model.isSaving ? "Saving…" : "Continue") {
                Task { try? await model.save(); await app.refreshPhase() }
            }.disabled(model.isSaving)
        }.navigationTitle("Set up Pitchly")
    }
}
