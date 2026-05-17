import AVFAudio
import Combine
import Foundation
import PitchlyCore
import Vapi

/// Live voice-call controller backed by the Vapi iOS SDK.
///
/// The `clientToken` from the Pitchly backend is the Vapi assistant ID.
/// `Vapi.start(assistantId:)` creates a web call and joins the Daily room;
/// the SDK's Combine `eventPublisher` emits lifecycle events forwarded to
/// `onState` on the MainActor. The subscription lives for the controller's
/// lifetime (released in deinit) so a connection-drop `.error` is never lost
/// to an early teardown; `end()` requests a stop and lets the SDK's real
/// terminal/error event drive state, with a bounded fallback so the UI never
/// hangs if the SDK goes silent.
@MainActor
final class VapiVoiceCallController: VoiceCallController {
    var onState: (@MainActor (VoiceCallState) -> Void)?

    private var vapi: Vapi?
    private var cancellable: AnyCancellable?
    private var terminalObserved = false
    private var fallbackTask: Task<Void, Never>?

    func start(clientToken: String) async throws {
        // Pre-flight microphone permission so we fail cleanly instead of
        // crashing on first Daily mic access.
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { throw VoiceCallError.micPermissionDenied }

        onState?(.connecting)
        let instance = Vapi(publicKey: "")
        self.vapi = instance

        cancellable = instance.eventPublisher
            .sink { event in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch event {
                    case .callDidStart:
                        self.onState?(.active)
                    case .callDidEnd:
                        self.markTerminal()
                        self.onState?(.ended)
                    case .error:
                        self.markTerminal()
                        self.onState?(.failed)
                    default:
                        break
                    }
                }
            }

        try await instance.start(assistantId: clientToken)
    }

    func end() async {
        guard !terminalObserved else { return }
        vapi?.stop()
        fallbackTask?.cancel()
        fallbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let self, !Task.isCancelled, !self.terminalObserved else { return }
            self.terminalObserved = true
            self.onState?(.ended)
        }
    }

    private func markTerminal() {
        terminalObserved = true
        fallbackTask?.cancel()
        fallbackTask = nil
    }

    deinit {
        cancellable?.cancel()
        fallbackTask?.cancel()
    }
}
