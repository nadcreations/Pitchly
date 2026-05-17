import Foundation

public enum VoiceCallState: Equatable, Sendable {
    case connecting, active, ended, failed
}

public enum VoiceCallError: Error, Equatable {
    case micPermissionDenied
    case message(String)
    /// Preserves the original `VoiceCallError(message:)` call sites.
    public init(message: String) { self = .message(message) }
}

/// Abstracts the voice-vendor SDK so session orchestration is unit-testable.
@MainActor
public protocol VoiceCallController: AnyObject {
    var onState: (@MainActor (VoiceCallState) -> Void)? { get set }
    func start(clientToken: String) async throws
    func end() async
}

/// Deterministic controller for tests/previews/pre-SDK dev.
@MainActor
public final class FakeVoiceCallController: VoiceCallController {
    public init() {}
    public var onState: (@MainActor (VoiceCallState) -> Void)?
    public var autoActivate = true
    public var startError = false
    public private(set) var lastToken: String?

    public func start(clientToken: String) async throws {
        if startError { throw VoiceCallError(message: "fake start failed") }
        lastToken = clientToken
        onState?(.connecting)
        if autoActivate { onState?(.active) }
    }
    public func end() async { onState?(.ended) }
    func emit(_ s: VoiceCallState) { onState?(s) }
}
