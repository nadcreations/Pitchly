import Foundation

public protocol SupabaseGateway: Sendable {
    var currentUserID: String? { get }
    /// Anonymous Supabase Auth — assigns a real `user_id` without a provider.
    /// Used as the default sign-in path while SiwA is bypassed; idempotent
    /// when a session already exists.
    func signInAnonymously() async throws
    func signInWithApple(idToken: String, nonce: String) async throws
    func signOut() async throws
    func currentAccessToken() async throws -> String
    func fetchScenarios() async throws -> [Scenario]
    func fetchPersonas(scenarioID: String) async throws -> [Persona]
    func fetchHistory() async throws -> [SessionSummary]
    func fetchScorecard(sessionID: String) async throws -> Scorecard?

    func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus
    func fetchProgress() async throws -> ProgressSummary?
    func loadProfile() async throws -> Profile?
    func saveProfile(_ profile: Profile) async throws
}

public struct GatewayError: Error, Equatable {
    public let message: String
    public init(message: String) { self.message = message }
}

/// In-memory gateway for tests, SwiftUI previews, and pre-credential dev.
/// Test/preview-only: seed properties are not synchronized; drive from a
/// single context (as tests do). `@unchecked Sendable` is deliberate.
public final class FakeSupabaseGateway: SupabaseGateway, @unchecked Sendable {
    public init() {}
    private let lock = NSLock()
    private var _userID: String?
    private var _profile: Profile?

    public var scenariosSeed: [Scenario] = []
    public var personasSeed: [Persona] = []
    public var historySeed: [SessionSummary] = []
    public var scorecardSeed: [String: Scorecard] = [:]
    public var progressSeed: ProgressSummary?
    public var sessionStatusQueue: [SessionStatus] = []
    private var _lastStatus: SessionStatus = .scoring
    public var errorNext = false

    /// Seed a user ID so `currentAccessToken()` does not throw in offline mode.
    public var userIDSeed: String? {
        get { lock.withLock { _userID } }
        set { lock.withLock { _userID = newValue } }
    }

    /// One-shot error injection. Reads+resets `errorNext` under the lock so it
    /// is safe even if a test inadvertently introduces concurrency.
    private func guardError() throws {
        let shouldThrow = lock.withLock {
            guard errorNext else { return false }
            errorNext = false
            return true
        }
        if shouldThrow { throw GatewayError(message: "seeded error") }
    }
    public var currentUserID: String? { lock.withLock { _userID } }

    public func signInAnonymously() async throws {
        try guardError()
        lock.withLock { _userID = _userID ?? "fake-anon-user" }
    }
    public func signInWithApple(idToken: String, nonce: String) async throws {
        try guardError()
        lock.withLock { _userID = "fake-user" }
    }
    public func signOut() async throws {
        lock.withLock { _userID = nil; _profile = nil }
    }
    public func currentAccessToken() async throws -> String {
        try guardError()
        guard currentUserID != nil else { throw GatewayError(message: "not signed in") }
        return "fake-access-token"
    }
    public func fetchScenarios() async throws -> [Scenario] {
        try guardError()
        return scenariosSeed
    }
    public func fetchPersonas(scenarioID: String) async throws -> [Persona] {
        try guardError()
        return personasSeed.filter { $0.scenarioID == scenarioID }
    }
    public func fetchHistory() async throws -> [SessionSummary] {
        try guardError()
        return historySeed
    }
    public func fetchScorecard(sessionID: String) async throws -> Scorecard? {
        try guardError()
        return scorecardSeed[sessionID]
    }
    public func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus {
        try guardError()
        if !sessionStatusQueue.isEmpty { _lastStatus = sessionStatusQueue.removeFirst() }
        return _lastStatus
    }
    public func fetchProgress() async throws -> ProgressSummary? {
        try guardError()
        return progressSeed
    }
    public func loadProfile() async throws -> Profile? {
        try guardError()
        return lock.withLock { _profile }
    }
    public func saveProfile(_ profile: Profile) async throws {
        try guardError()
        lock.withLock { _profile = profile }
    }
}
