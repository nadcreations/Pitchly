import Combine
import Foundation
import PitchlyCore
import Vapi

/// Live voice-call controller backed by the Vapi iOS SDK.
///
/// The `clientToken` supplied by the Pitchly backend is the Vapi assistant ID.
/// `Vapi.start(assistantId:)` creates a web call via the Vapi API and joins the
/// resulting Daily room; the SDK's `eventPublisher` (a Combine publisher) emits
/// lifecycle events which are forwarded to `onState` on the MainActor.
@MainActor
final class VapiVoiceCallController: VoiceCallController {
    var onState: (@MainActor (VoiceCallState) -> Void)?

    private var vapi: Vapi?
    private var cancellable: AnyCancellable?

    func start(clientToken: String) async throws {
        onState?(.connecting)

        // Vapi(publicKey:) takes the Vapi project public key.
        // The Pitchly backend embeds this in the clientToken it returns from
        // start-session; for the web-call flow the token is the assistant ID
        // and the publicKey must be configured via the project.  We initialise
        // Vapi with an empty public key and drive the call through
        // start(assistantId:) which is the correct "join call from token" path.
        let instance = Vapi(publicKey: "")
        self.vapi = instance

        // Subscribe to the Combine publisher before starting the call so we
        // don't miss early events.  Callbacks can arrive on any thread; we
        // explicitly hop to MainActor before invoking onState.
        cancellable = instance.eventPublisher
            .sink { [weak self] event in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch event {
                    case .callDidStart:
                        self.onState?(.active)
                    case .callDidEnd:
                        self.onState?(.ended)
                    case .error:
                        self.onState?(.failed)
                    default:
                        break
                    }
                }
            }

        // start(assistantId:) hits the Vapi REST API to create the web call
        // then joins the Daily room.  The returned WebCallResponse is unused
        // here; lifecycle is tracked entirely via eventPublisher.
        try await instance.start(assistantId: clientToken)
    }

    func end() async {
        // stop() is non-async and non-throwing; it internally dispatches a Task
        // that calls call?.leave().  We call onState(.ended) after requesting
        // the stop so the UI transitions immediately.
        vapi?.stop()
        cancellable?.cancel()
        cancellable = nil
        onState?(.ended)
    }
}
