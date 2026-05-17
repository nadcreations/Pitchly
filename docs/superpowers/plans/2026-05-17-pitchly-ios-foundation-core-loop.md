# Pitchly iOS — Foundation + Non-Voice Core Loop (Plan 2a) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the testable iOS foundation and every non-voice screen of the Pitchly MVP — a local `PitchlyCore` Swift package (config, backend-matching models, networking, Supabase gateway, view-model logic, SwiftData cache, all `swift test`-driven) plus the SwiftUI app shell (Sign in with Apple, onboarding, scenario catalog, history/progress, scorecard rendering, 3-tab shell).

**Architecture:** Pure/logic code lives in a local SwiftPM package `PitchlyCore` so it is unit-tested with `swift test` (no simulator, true TDD). The existing Xcode app target `Pitchly` depends on `PitchlyCore` + `supabase-swift`, and contains only SwiftUI views + SwiftData wiring + Sign in with Apple UI (verified by build + a written manual smoke checklist, per the spec's testing strategy — UI/realtime are not red-green unit-testable). The live voice call is **out of scope** (Plan 2b).

**Tech Stack:** Swift 6.2, Xcode 26.2, SwiftUI, Observation (`@Observable`), SwiftData (iOS 17+), Swift Testing (`import Testing`), `supabase-swift` (Auth + PostgREST + Realtime), AuthenticationServices (Sign in with Apple).

**Spec:** `docs/superpowers/specs/2026-05-16-pitchly-mvp-core-loop-design.md`
**Backend it consumes (Plan 1, implemented on branch `backend-core-loop`):** Supabase Auth (Sign in with Apple); tables `profiles/scenarios/personas/sessions/scorecards/progress_summaries` (RLS: user reads own; scenarios/personas readable by any authed user); edge function `POST {functionsBaseURL}/start-session` with `Authorization: Bearer <supabase jwt>`, body `{"personaId":"..."}` → `{"sessionId","clientToken"}`.

---

## Prerequisites (one-time, before Task 1)

- Xcode 16+ / Swift 6+ (verified: Xcode 26.2, Swift 6.2.3). Toolchain-only tasks use `swift`; app tasks use `xcodebuild` + the iOS Simulator (any installed iPhone simulator).
- A hosted Supabase project's **anon** key + URL + functions base URL (client-safe values only — never the service-role key). Until provided, the app uses `FakeSupabaseGateway`; supply real values in `Pitchly/Secrets.xcconfig` (git-ignored) at the integration task.
- Sign in with Apple capability requires a real Apple Developer team/bundle id at device-run time; the simulator + `FakeSupabaseGateway` path is exercised without it.

## File Structure

```
PitchlyCore/                                  # NEW local SwiftPM package (pure/logic, swift test)
  Package.swift
  Sources/PitchlyCore/
    Config.swift                              # PitchlyConfig (URLs/keys), loaded from env/dict
    Models.swift                              # Stage, Difficulty, SessionStatus, RoleType, Scenario,
                                              #   Persona, ScoreDimension, BetterLine, Scorecard,
                                              #   SessionSummary, ProgressSummary, Profile, StartSessionResponse
    APIError.swift                            # APIError enum
    HTTPTransport.swift                       # HTTPTransport protocol + URLSessionTransport + helpers
    StartSessionAPI.swift                     # StartSessionAPI (calls /start-session)
    SupabaseGateway.swift                     # SupabaseGateway protocol + FakeSupabaseGateway
    Grade.swift                               # letter/band display + recentTrend()
    AppModel.swift                            # auth/onboarding state machine
    OnboardingModel.swift
    CatalogModel.swift                        # groups scenarios by stage
    HistoryModel.swift                        # history + progress + trend
    ScorecardModel.swift
  Tests/PitchlyCoreTests/
    ModelsTests.swift
    StartSessionAPITests.swift
    GradeTests.swift
    AppModelTests.swift
    OnboardingModelTests.swift
    CatalogModelTests.swift
    HistoryModelTests.swift
    ScorecardModelTests.swift
    Fixtures.swift                            # JSON fixtures matching backend payloads

Pitchly/                                      # EXISTING Xcode app target (SwiftUI only)
  PitchlyApp.swift                            # MODIFY: inject deps, SwiftData container, root = RootView
  RootView.swift                              # NEW: auth gate → onboarding → MainTabView
  Features/
    Auth/SignInView.swift                     # Sign in with Apple
    Onboarding/OnboardingView.swift
    Catalog/CatalogView.swift, ScenarioDetailView.swift
    History/HistoryView.swift
    Scorecard/ScorecardView.swift
    Profile/ProfileView.swift
    MainTabView.swift
  Cache/CacheModels.swift                     # SwiftData @Model cached projections
  Cache/CacheStore.swift                      # projection/merge over ModelContext
  Support/SupabaseGatewayLive.swift           # supabase-swift impl of SupabaseGateway
  Support/AppleSignIn.swift                   # ASAuthorization → (idToken, nonce)
  Secrets.xcconfig                            # git-ignored; SUPABASE_URL / ANON / FUNCTIONS_BASE
  (DELETE Item.swift, ContentView.swift — template leftovers)

Pitchly/CacheStoreTests (Xcode test target)   # SwiftData cache tests (needs Xcode/simulator)
```

**Boundaries:** `PitchlyCore` has zero UIKit/SwiftUI; depends only on Foundation (+ `supabase-swift` types are NOT imported here — the gateway is a protocol; the live impl lives in the app). SwiftData cache lives in the app target (SwiftData needs the app's model container) and is tested via the Xcode test target. Views are thin and consume `@Observable` models from `PitchlyCore`.

---

### Task 1: PitchlyCore package + toolchain proof

**Files:** Create `PitchlyCore/Package.swift`, `PitchlyCore/Sources/PitchlyCore/Config.swift`, `PitchlyCore/Tests/PitchlyCoreTests/ConfigTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/ConfigTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@Test func configReadsFromDictionary() throws {
    let c = try PitchlyConfig(dict: [
        "SUPABASE_URL": "https://x.supabase.co",
        "SUPABASE_ANON_KEY": "anon123",
        "FUNCTIONS_BASE_URL": "https://x.functions.supabase.co",
    ])
    #expect(c.supabaseURL.absoluteString == "https://x.supabase.co")
    #expect(c.supabaseAnonKey == "anon123")
    #expect(c.functionsBaseURL.absoluteString == "https://x.functions.supabase.co")
}

@Test func configThrowsOnMissingKey() {
    #expect(throws: PitchlyConfig.ConfigError.self) {
        _ = try PitchlyConfig(dict: ["SUPABASE_URL": "https://x.supabase.co"])
    }
}
```

- [ ] **Step 2: Create the package manifest and run to verify it fails**

Create `PitchlyCore/Package.swift`:
```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PitchlyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PitchlyCore", targets: ["PitchlyCore"])],
    targets: [
        .target(name: "PitchlyCore"),
        .testTarget(name: "PitchlyCoreTests", dependencies: ["PitchlyCore"]),
    ]
)
```
Run: `cd PitchlyCore && swift test`
Expected: FAIL — `error: no such module 'PitchlyCore'` / `cannot find 'PitchlyConfig'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/Config.swift`:
```swift
import Foundation

public struct PitchlyConfig: Sendable {
    public let supabaseURL: URL
    public let supabaseAnonKey: String
    public let functionsBaseURL: URL

    public enum ConfigError: Error, Equatable { case missing(String), invalidURL(String) }

    public init(dict: [String: String]) throws {
        func req(_ k: String) throws -> String {
            guard let v = dict[k], !v.isEmpty else { throw ConfigError.missing(k) }
            return v
        }
        func url(_ k: String) throws -> URL {
            let s = try req(k)
            guard let u = URL(string: s) else { throw ConfigError.invalidURL(k) }
            return u
        }
        self.supabaseURL = try url("SUPABASE_URL")
        self.supabaseAnonKey = try req("SUPABASE_ANON_KEY")
        self.functionsBaseURL = try url("FUNCTIONS_BASE_URL")
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): PitchlyCore package + config

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 2: Domain models (match backend JSON exactly)

**Files:** Create `PitchlyCore/Sources/PitchlyCore/Models.swift`, `PitchlyCore/Tests/PitchlyCoreTests/Fixtures.swift`, `PitchlyCore/Tests/PitchlyCoreTests/ModelsTests.swift`

- [ ] **Step 1: Write the failing test + fixtures**

Create `PitchlyCore/Tests/PitchlyCoreTests/Fixtures.swift`:
```swift
enum Fixtures {
    static let scenario = """
    {"id":"sc1","slug":"htc-discovery-warm","title":"Warm Inbound Discovery",
     "stage":"discovery","difficulty":"easy","description":"d","is_active":true,"sort_order":1}
    """
    static let persona = """
    {"id":"p1","scenario_id":"sc1","name":"Jordan Reyes","voice_id":"voice_warm_male",
     "system_prompt":"BE JORDAN","difficulty":"easy"}
    """
    static let scorecard = """
    {"id":"sca1","session_id":"s1","overall":72,"letter":"C",
     "dimensions":[{"key":"rapport","label":"Rapport & Frame Control","score":70,"weight":0.15,
       "evidence_quote":"hi","ts_ms":1200}],
     "strengths":["a","b"],"gaps":["c","d"],
     "better_lines":[{"ts_ms":9000,"you_said":"x","suggested":"y","why":"z"}],
     "summary":"ok","rubric_version":"htc.v1","model_version":"claude-opus-4-7",
     "created_at":"2026-05-16T00:00:00Z"}
    """
    static let progress = """
    {"sessions_completed":3,"avg_overall":74,"per_dimension_avg":{"rapport":70},
     "best_grade":"B","last_session_at":"2026-05-16T00:00:00Z"}
    """
    static let session = """
    {"id":"s1","scenario_id":"sc1","persona_id":"p1","status":"scored",
     "duration_seconds":240,"created_at":"2026-05-16T00:00:00Z"}
    """
}
```

Create `PitchlyCore/Tests/PitchlyCoreTests/ModelsTests.swift`:
```swift
import Testing
import Foundation
@testable import PitchlyCore

private func decode<T: Decodable>(_ t: T.Type, _ s: String) throws -> T {
    try PitchlyJSON.decoder.decode(T.self, from: Data(s.utf8))
}

@Test func decodesScenario() throws {
    let s = try decode(Scenario.self, Fixtures.scenario)
    #expect(s.id == "sc1"); #expect(s.stage == .discovery)
    #expect(s.difficulty == .easy); #expect(s.sortOrder == 1)
}

@Test func decodesPersona() throws {
    let p = try decode(Persona.self, Fixtures.persona)
    #expect(p.scenarioID == "sc1"); #expect(p.voiceID == "voice_warm_male")
    #expect(p.systemPrompt == "BE JORDAN")
}

@Test func decodesScorecard() throws {
    let c = try decode(Scorecard.self, Fixtures.scorecard)
    #expect(c.overall == 72); #expect(c.letter == "C")
    #expect(c.dimensions.first?.key == "rapport")
    #expect(c.dimensions.first?.evidenceQuote == "hi")
    #expect(c.betterLines.first?.youSaid == "x")
    #expect(c.strengths.count == 2)
}

@Test func decodesProgressAndSession() throws {
    let pr = try decode(ProgressSummary.self, Fixtures.progress)
    #expect(pr.sessionsCompleted == 3); #expect(pr.avgOverall == 74)
    #expect(pr.perDimensionAvg["rapport"] == 70)
    let se = try decode(SessionSummary.self, Fixtures.session)
    #expect(se.status == .scored); #expect(se.durationSeconds == 240)
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter ModelsTests`
Expected: FAIL — `cannot find 'PitchlyJSON'` / `Scenario` etc.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/Models.swift`:
```swift
import Foundation

public enum PitchlyJSON {
    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

public enum Stage: String, Codable, Sendable, CaseIterable {
    case discovery, pitch, objection, price_close, follow_up
    public var title: String {
        switch self {
        case .discovery: "Discovery"
        case .pitch: "Pitch"
        case .objection: "Objection Handling"
        case .price_close: "Price & Close"
        case .follow_up: "Follow-up"
        }
    }
}

public enum Difficulty: String, Codable, Sendable { case easy, medium, hard }

public enum SessionStatus: String, Codable, Sendable {
    case created, in_progress, completed, scoring, scored, failed, abandoned
}

public enum RoleType: String, Codable, Sendable, CaseIterable {
    case closer, setter, coach, agency, other
}

public struct Scenario: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let slug: String
    public let title: String
    public let stage: Stage
    public let difficulty: Difficulty
    public let description: String
    public let sortOrder: Int
    enum CodingKeys: String, CodingKey {
        case id, slug, title, stage, difficulty, description
        case sortOrder = "sort_order"
    }
}

public struct Persona: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let scenarioID: String
    public let name: String
    public let voiceID: String
    public let systemPrompt: String
    public let difficulty: Difficulty
    enum CodingKeys: String, CodingKey {
        case id, name, difficulty
        case scenarioID = "scenario_id"
        case voiceID = "voice_id"
        case systemPrompt = "system_prompt"
    }
}

public struct ScoreDimension: Codable, Sendable, Equatable, Identifiable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let score: Int
    public let weight: Double
    public let evidenceQuote: String
    public let tsMs: Int
    enum CodingKeys: String, CodingKey {
        case key, label, score, weight
        case evidenceQuote = "evidence_quote"
        case tsMs = "ts_ms"
    }
}

public struct BetterLine: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { tsMs }
    public let tsMs: Int
    public let youSaid: String
    public let suggested: String
    public let why: String
    enum CodingKeys: String, CodingKey {
        case tsMs = "ts_ms"
        case youSaid = "you_said"
        case suggested, why
    }
}

public struct Scorecard: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let sessionID: String
    public let overall: Int
    public let letter: String
    public let dimensions: [ScoreDimension]
    public let strengths: [String]
    public let gaps: [String]
    public let betterLines: [BetterLine]
    public let summary: String
    public let rubricVersion: String
    public let modelVersion: String
    public let createdAt: Date
    enum CodingKeys: String, CodingKey {
        case id, overall, letter, dimensions, strengths, gaps, summary
        case sessionID = "session_id"
        case betterLines = "better_lines"
        case rubricVersion = "rubric_version"
        case modelVersion = "model_version"
        case createdAt = "created_at"
    }
}

public struct SessionSummary: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let scenarioID: String
    public let personaID: String
    public let status: SessionStatus
    public let durationSeconds: Int?
    public let createdAt: Date
    enum CodingKeys: String, CodingKey {
        case id, status
        case scenarioID = "scenario_id"
        case personaID = "persona_id"
        case durationSeconds = "duration_seconds"
        case createdAt = "created_at"
    }
}

public struct ProgressSummary: Codable, Sendable, Equatable {
    public let sessionsCompleted: Int
    public let avgOverall: Int
    public let perDimensionAvg: [String: Int]
    public let bestGrade: String?
    public let lastSessionAt: Date?
    enum CodingKeys: String, CodingKey {
        case sessionsCompleted = "sessions_completed"
        case avgOverall = "avg_overall"
        case perDimensionAvg = "per_dimension_avg"
        case bestGrade = "best_grade"
        case lastSessionAt = "last_session_at"
    }
}

public struct Profile: Codable, Sendable, Equatable {
    public let id: String
    public var displayName: String?
    public var role: RoleType
    public var typicalDealValue: Double?
    public init(id: String, displayName: String? = nil, role: RoleType = .closer, typicalDealValue: Double? = nil) {
        self.id = id; self.displayName = displayName; self.role = role; self.typicalDealValue = typicalDealValue
    }
    enum CodingKeys: String, CodingKey {
        case id, role
        case displayName = "display_name"
        case typicalDealValue = "typical_deal_value"
    }
}

public struct StartSessionResponse: Codable, Sendable, Equatable {
    public let sessionId: String
    public let clientToken: String
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter ModelsTests`
Expected: PASS — 4 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): domain models matching backend JSON

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 3: Start-session API client

**Files:** Create `PitchlyCore/Sources/PitchlyCore/APIError.swift`, `HTTPTransport.swift`, `StartSessionAPI.swift`, `PitchlyCore/Tests/PitchlyCoreTests/StartSessionAPITests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/StartSessionAPITests.swift`:
```swift
import Testing
import Foundation
@testable import PitchlyCore

private struct StubTransport: HTTPTransport {
    let handler: @Sendable (URLRequest) throws -> (Data, Int)
    func send(_ request: URLRequest) async throws -> (Data, Int) { try handler(request) }
}

private let base = URL(string: "https://x.functions.supabase.co")!

@Test func startSessionSuccess() async throws {
    var captured: URLRequest?
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { req in
        captured = req
        return (Data(#"{"sessionId":"s9","clientToken":"tok"}"#.utf8), 200)
    })
    let r = try await api.startSession(personaID: "p1", accessToken: "jwt")
    #expect(r.sessionId == "s9"); #expect(r.clientToken == "tok")
    #expect(captured?.url?.absoluteString == "https://x.functions.supabase.co/start-session")
    #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer jwt")
}

@Test func startSessionUnauthorized() async {
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { _ in (Data("no".utf8), 401) })
    await #expect(throws: APIError.unauthorized) {
        _ = try await api.startSession(personaID: "p1", accessToken: "bad")
    }
}

@Test func startSessionServerError() async {
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { _ in (Data("boom".utf8), 500) })
    await #expect(throws: APIError.self) {
        _ = try await api.startSession(personaID: "p1", accessToken: "jwt")
    }
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter StartSessionAPITests`
Expected: FAIL — `cannot find 'HTTPTransport'` / `StartSessionAPI` / `APIError`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/APIError.swift`:
```swift
import Foundation

public enum APIError: Error, Equatable {
    case unauthorized
    case server(Int)
    case decoding
    case transport
}
```

Create `PitchlyCore/Sources/PitchlyCore/HTTPTransport.swift`:
```swift
import Foundation

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, Int)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }
    public func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            return (data, code)
        } catch {
            throw APIError.transport
        }
    }
}
```

Create `PitchlyCore/Sources/PitchlyCore/StartSessionAPI.swift`:
```swift
import Foundation

public struct StartSessionAPI: Sendable {
    private let baseURL: URL
    private let transport: HTTPTransport
    public init(baseURL: URL, transport: HTTPTransport) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public func startSession(personaID: String, accessToken: String) async throws -> StartSessionResponse {
        var req = URLRequest(url: baseURL.appendingPathComponent("start-session"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try PitchlyJSON.encoder.encode(["personaId": personaID])

        let (data, code) = try await transport.send(req)
        switch code {
        case 200:
            do { return try PitchlyJSON.decoder.decode(StartSessionResponse.self, from: data) }
            catch { throw APIError.decoding }
        case 401:
            throw APIError.unauthorized
        default:
            throw APIError.server(code)
        }
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter StartSessionAPITests`
Expected: PASS — 3 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): start-session API client with injectable transport

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 4: SupabaseGateway protocol + Fake

**Files:** Create `PitchlyCore/Sources/PitchlyCore/SupabaseGateway.swift`, `PitchlyCore/Tests/PitchlyCoreTests/FakeGatewayTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/FakeGatewayTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@Test func fakeGatewaySignInAndProfile() async throws {
    let g = FakeSupabaseGateway()
    #expect(g.currentUserID == nil)
    try await g.signInWithApple(idToken: "id", nonce: "n")
    #expect(g.currentUserID == "fake-user")
    #expect(try await g.loadProfile() == nil)
    var p = Profile(id: "fake-user"); p.role = .coach
    try await g.saveProfile(p)
    #expect(try await g.loadProfile()?.role == .coach)
    let tok = try await g.currentAccessToken()
    #expect(!tok.isEmpty)
    try await g.signOut()
    #expect(g.currentUserID == nil)
}

@Test func fakeGatewaySeededReads() async throws {
    let g = FakeSupabaseGateway()
    g.scenariosSeed = [ .init(id: "sc1", slug: "x", title: "T", stage: .discovery,
                              difficulty: .easy, description: "d", sortOrder: 1) ]
    let s = try await g.fetchScenarios()
    #expect(s.count == 1)
    g.errorNext = true
    await #expect(throws: Error.self) { _ = try await g.fetchScenarios() }
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter FakeGatewayTests`
Expected: FAIL — `cannot find 'FakeSupabaseGateway'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/SupabaseGateway.swift`:
```swift
import Foundation

public protocol SupabaseGateway: Sendable {
    var currentUserID: String? { get }
    func signInWithApple(idToken: String, nonce: String) async throws
    func signOut() async throws
    func currentAccessToken() async throws -> String
    func fetchScenarios() async throws -> [Scenario]
    func fetchPersonas(scenarioID: String) async throws -> [Persona]
    func fetchHistory() async throws -> [SessionSummary]
    func fetchScorecard(sessionID: String) async throws -> Scorecard?
    func fetchProgress() async throws -> ProgressSummary?
    func loadProfile() async throws -> Profile?
    func saveProfile(_ profile: Profile) async throws
}

public struct GatewayError: Error, Equatable { public let message: String }

/// In-memory gateway for tests, previews, and pre-credential development.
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
    public var errorNext = false

    private func guardError() throws {
        if errorNext { errorNext = false; throw GatewayError(message: "seeded error") }
    }
    public var currentUserID: String? { lock.withLock { _userID } }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        try guardError(); lock.withLock { _userID = "fake-user" }
    }
    public func signOut() async throws { lock.withLock { _userID = nil; _profile = nil } }
    public func currentAccessToken() async throws -> String {
        try guardError()
        guard currentUserID != nil else { throw GatewayError(message: "not signed in") }
        return "fake-access-token"
    }
    public func fetchScenarios() async throws -> [Scenario] { try guardError(); return scenariosSeed }
    public func fetchPersonas(scenarioID: String) async throws -> [Persona] {
        try guardError(); return personasSeed.filter { $0.scenarioID == scenarioID }
    }
    public func fetchHistory() async throws -> [SessionSummary] { try guardError(); return historySeed }
    public func fetchScorecard(sessionID: String) async throws -> Scorecard? {
        try guardError(); return scorecardSeed[sessionID]
    }
    public func fetchProgress() async throws -> ProgressSummary? { try guardError(); return progressSeed }
    public func loadProfile() async throws -> Profile? { try guardError(); return lock.withLock { _profile } }
    public func saveProfile(_ profile: Profile) async throws {
        try guardError(); lock.withLock { _profile = profile }
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter FakeGatewayTests`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): SupabaseGateway protocol + in-memory fake

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 5: Grade helpers + score trend

**Files:** Create `PitchlyCore/Sources/PitchlyCore/Grade.swift`, `PitchlyCore/Tests/PitchlyCoreTests/GradeTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/GradeTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@Test func letterBands() {
    #expect(Grade.letter(for: 90) == "A")
    #expect(Grade.letter(for: 89) == "B")
    #expect(Grade.letter(for: 70) == "C")
    #expect(Grade.letter(for: 59) == "F")
}

@Test func recentTrendTakesLastN() {
    #expect(Grade.recentTrend([10,20,30,40], limit: 3) == [20,30,40])
    #expect(Grade.recentTrend([5], limit: 3) == [5])
    #expect(Grade.recentTrend([], limit: 3) == [])
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter GradeTests`
Expected: FAIL — `cannot find 'Grade'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/Grade.swift`:
```swift
import Foundation

public enum Grade {
    /// Mirrors the backend rubric letter bands (htc.v1).
    public static func letter(for overall: Int) -> String {
        switch overall {
        case 90...: "A"
        case 80...: "B"
        case 70...: "C"
        case 60...: "D"
        default: "F"
        }
    }
    public static func recentTrend(_ values: [Int], limit: Int) -> [Int] {
        Array(values.suffix(limit))
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter GradeTests`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): grade band + recent-trend helpers

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 6: AppModel (auth/onboarding state machine)

**Files:** Create `PitchlyCore/Sources/PitchlyCore/AppModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/AppModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/AppModelTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@MainActor
@Test func bootstrapSignedOut() async {
    let g = FakeSupabaseGateway()
    let m = AppModel(gateway: g)
    await m.bootstrap()
    #expect(m.phase == .signedOut)
}

@MainActor
@Test func signInThenNeedsOnboardingThenReady() async throws {
    let g = FakeSupabaseGateway()
    let m = AppModel(gateway: g)
    try await m.signInWithApple(idToken: "id", nonce: "n")
    #expect(m.phase == .needsOnboarding)          // no profile yet
    var p = Profile(id: "fake-user"); p.role = .closer
    try await g.saveProfile(p)
    await m.refreshPhase()
    #expect(m.phase == .ready)
    try await m.signOut()
    #expect(m.phase == .signedOut)
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter AppModelTests`
Expected: FAIL — `cannot find 'AppModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/AppModel.swift`:
```swift
import Foundation
import Observation

@MainActor
@Observable
public final class AppModel {
    public enum Phase: Equatable { case loading, signedOut, needsOnboarding, ready }
    public private(set) var phase: Phase = .loading
    public let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func bootstrap() async { await refreshPhase() }

    public func refreshPhase() async {
        guard gateway.currentUserID != nil else { phase = .signedOut; return }
        let profile = try? await gateway.loadProfile()
        phase = (profile == nil) ? .needsOnboarding : .ready
    }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        try await gateway.signInWithApple(idToken: idToken, nonce: nonce)
        await refreshPhase()
    }

    public func signOut() async throws {
        try await gateway.signOut()
        await refreshPhase()
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter AppModelTests`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): AppModel auth/onboarding phase machine

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 7: OnboardingModel

**Files:** Create `PitchlyCore/Sources/PitchlyCore/OnboardingModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/OnboardingModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/OnboardingModelTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@MainActor
@Test func onboardingSavesProfile() async throws {
    let g = FakeSupabaseGateway()
    try await g.signInWithApple(idToken: "i", nonce: "n")
    let m = OnboardingModel(gateway: g)
    m.role = .coach
    m.dealValueRange = .midHigh           // "$5k–$15k"
    try await m.save()
    let saved = try await g.loadProfile()
    #expect(saved?.role == .coach)
    #expect(saved?.typicalDealValue == DealValueRange.midHigh.midpoint)
}

@MainActor
@Test func onboardingSkipDealValue() async throws {
    let g = FakeSupabaseGateway()
    try await g.signInWithApple(idToken: "i", nonce: "n")
    let m = OnboardingModel(gateway: g)
    m.role = .setter
    m.dealValueRange = nil
    try await m.save()
    #expect(try await g.loadProfile()?.typicalDealValue == nil)
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter OnboardingModelTests`
Expected: FAIL — `cannot find 'OnboardingModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/OnboardingModel.swift`:
```swift
import Foundation
import Observation

public enum DealValueRange: String, CaseIterable, Sendable, Identifiable {
    case low, lowMid, midHigh, high
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .low: "Under $2k"
        case .lowMid: "$2k–$5k"
        case .midHigh: "$5k–$15k"
        case .high: "$15k+"
        }
    }
    public var midpoint: Double {
        switch self {
        case .low: 1000
        case .lowMid: 3500
        case .midHigh: 10000
        case .high: 20000
        }
    }
}

@MainActor
@Observable
public final class OnboardingModel {
    public var role: RoleType = .closer
    public var dealValueRange: DealValueRange?
    public private(set) var isSaving = false
    private let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func save() async throws {
        guard let uid = gateway.currentUserID else { throw GatewayError(message: "not signed in") }
        isSaving = true
        defer { isSaving = false }
        let profile = Profile(id: uid, displayName: nil, role: role,
                              typicalDealValue: dealValueRange?.midpoint)
        try await gateway.saveProfile(profile)
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter OnboardingModelTests`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): OnboardingModel + deal-value ranges

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 8: CatalogModel (group scenarios by stage)

**Files:** Create `PitchlyCore/Sources/PitchlyCore/CatalogModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/CatalogModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/CatalogModelTests.swift`:
```swift
import Testing
@testable import PitchlyCore

private func scn(_ id: String, _ stage: Stage, _ order: Int) -> Scenario {
    .init(id: id, slug: id, title: id, stage: stage, difficulty: .easy, description: "d", sortOrder: order)
}

@MainActor
@Test func catalogGroupsByStageSortedWithinGroup() async {
    let g = FakeSupabaseGateway()
    g.scenariosSeed = [ scn("b", .discovery, 2), scn("a", .discovery, 1), scn("c", .objection, 1) ]
    let m = CatalogModel(gateway: g)
    await m.load()
    guard case .loaded(let groups) = m.state else { Issue.record("not loaded"); return }
    #expect(groups.map(\.stage) == [.discovery, .objection])           // CaseIterable order
    #expect(groups.first?.scenarios.map(\.id) == ["a", "b"])           // by sortOrder
}

@MainActor
@Test func catalogErrorState() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    let m = CatalogModel(gateway: g)
    await m.load()
    if case .failed = m.state {} else { Issue.record("expected failed") }
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd PitchlyCore && swift test --filter CatalogModelTests`
Expected: FAIL — `cannot find 'CatalogModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/CatalogModel.swift`:
```swift
import Foundation
import Observation

public struct StageGroup: Equatable, Identifiable {
    public var id: String { stage.rawValue }
    public let stage: Stage
    public let scenarios: [Scenario]
}

@MainActor
@Observable
public final class CatalogModel {
    public enum State: Equatable { case loading, loaded([StageGroup]), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func load() async {
        state = .loading
        do {
            let scenarios = try await gateway.fetchScenarios()
            let groups: [StageGroup] = Stage.allCases.compactMap { stage in
                let items = scenarios.filter { $0.stage == stage }
                    .sorted { $0.sortOrder < $1.sortOrder }
                return items.isEmpty ? nil : StageGroup(stage: stage, scenarios: items)
            }
            state = .loaded(groups)
        } catch {
            state = .failed("Couldn't load scenarios. Pull to retry.")
        }
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `cd PitchlyCore && swift test --filter CatalogModelTests`
Expected: PASS — 2 tests pass.

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): CatalogModel grouping scenarios by stage

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 9: HistoryModel + ScorecardModel

**Files:** Create `PitchlyCore/Sources/PitchlyCore/HistoryModel.swift`, `ScorecardModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/HistoryModelTests.swift`, `ScorecardModelTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `PitchlyCore/Tests/PitchlyCoreTests/HistoryModelTests.swift`:
```swift
import Testing
import Foundation
@testable import PitchlyCore

@MainActor
@Test func historyLoadsSessionsAndTrend() async throws {
    let g = FakeSupabaseGateway()
    let d = Date(timeIntervalSince1970: 0)
    g.historySeed = [
        .init(id: "s1", scenarioID: "sc1", personaID: "p1", status: .scored, durationSeconds: 100, createdAt: d),
        .init(id: "s2", scenarioID: "sc1", personaID: "p1", status: .scoring, durationSeconds: nil, createdAt: d),
    ]
    g.progressSeed = .init(sessionsCompleted: 2, avgOverall: 71, perDimensionAvg: ["rapport": 70],
                           bestGrade: "C", lastSessionAt: d)
    let m = HistoryModel(gateway: g)
    await m.load()
    guard case .loaded(let data) = m.state else { Issue.record("not loaded"); return }
    #expect(data.sessions.count == 2)
    #expect(data.progress?.avgOverall == 71)
}

@MainActor
@Test func historyError() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    let m = HistoryModel(gateway: g)
    await m.load()
    if case .failed = m.state {} else { Issue.record("expected failed") }
}
```

Create `PitchlyCore/Tests/PitchlyCoreTests/ScorecardModelTests.swift`:
```swift
import Testing
import Foundation
@testable import PitchlyCore

@MainActor
@Test func scorecardLoads() async throws {
    let g = FakeSupabaseGateway()
    let sc = try PitchlyJSON.decoder.decode(Scorecard.self, from: Data(Fixtures.scorecard.utf8))
    g.scorecardSeed = ["s1": sc]
    let m = ScorecardModel(gateway: g, sessionID: "s1")
    await m.load()
    guard case .loaded(let card) = m.state else { Issue.record("not loaded"); return }
    #expect(card.overall == 72)
}

@MainActor
@Test func scorecardMissingIsFailed() async {
    let g = FakeSupabaseGateway()
    let m = ScorecardModel(gateway: g, sessionID: "nope")
    await m.load()
    if case .failed = m.state {} else { Issue.record("expected failed") }
}
```

- [ ] **Step 2: Run to verify they fail**

Run: `cd PitchlyCore && swift test --filter HistoryModelTests && swift test --filter ScorecardModelTests`
Expected: FAIL — `cannot find 'HistoryModel'` / `'ScorecardModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/HistoryModel.swift`:
```swift
import Foundation
import Observation

public struct HistoryData: Equatable {
    public let sessions: [SessionSummary]
    public let progress: ProgressSummary?
}

@MainActor
@Observable
public final class HistoryModel {
    public enum State: Equatable { case loading, loaded(HistoryData), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway

    public init(gateway: SupabaseGateway) { self.gateway = gateway }

    public func load() async {
        state = .loading
        do {
            async let sessions = gateway.fetchHistory()
            async let progress = gateway.fetchProgress()
            let data = HistoryData(sessions: try await sessions, progress: try await progress)
            state = .loaded(data)
        } catch {
            state = .failed("Couldn't load your history.")
        }
    }
}
```

Create `PitchlyCore/Sources/PitchlyCore/ScorecardModel.swift`:
```swift
import Foundation
import Observation

@MainActor
@Observable
public final class ScorecardModel {
    public enum State: Equatable { case loading, loaded(Scorecard), failed(String) }
    public private(set) var state: State = .loading
    private let gateway: SupabaseGateway
    private let sessionID: String

    public init(gateway: SupabaseGateway, sessionID: String) {
        self.gateway = gateway; self.sessionID = sessionID
    }

    public func load() async {
        state = .loading
        do {
            if let card = try await gateway.fetchScorecard(sessionID: sessionID) {
                state = .loaded(card)
            } else {
                state = .failed("Scorecard not ready yet.")
            }
        } catch {
            state = .failed("Couldn't load this scorecard.")
        }
    }
}
```

- [ ] **Step 4: Run to verify they pass**

Run: `cd PitchlyCore && swift test`
Expected: PASS — entire suite green (all tasks 1–9).

- [ ] **Step 5: Commit**

```bash
git add PitchlyCore
git commit -m "feat(ios): History + Scorecard view models

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 10: Xcode app — add PitchlyCore + supabase-swift, delete template, Secrets

**Files:** Modify `Pitchly.xcodeproj` (package deps), delete `Pitchly/Item.swift` + `Pitchly/ContentView.swift`, create `Pitchly/Secrets.xcconfig`, modify `.gitignore`

- [ ] **Step 1: Add a failing app-target check**

Create `Pitchly/Support/CoreLink.swift`:
```swift
import PitchlyCore

// Compile-time proof the app target links PitchlyCore.
enum CoreLink { static let ok = Grade.letter(for: 95) == "A" }
```
Run: `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -5`
Expected: FAIL — `no such module 'PitchlyCore'`.

- [ ] **Step 2: Add package dependencies in Xcode**

In Xcode: open `Pitchly.xcodeproj` → File ▸ Add Package Dependencies…
- Click **Add Local…**, choose the `PitchlyCore` folder, add `PitchlyCore` to the `Pitchly` target.
- Click the **+** / search field, enter `https://github.com/supabase/supabase-swift`, dependency rule **Up to Next Major** from `2.0.0`, add product **Supabase** to the `Pitchly` target.

- [ ] **Step 3: Delete template files + add Secrets + gitignore**

```bash
git rm Pitchly/Item.swift Pitchly/ContentView.swift
```
Create `Pitchly/Secrets.xcconfig`:
```
SUPABASE_URL = https:/$()/REPLACE.supabase.co
SUPABASE_ANON_KEY = REPLACE_ANON_KEY
FUNCTIONS_BASE_URL = https:/$()/REPLACE.functions.supabase.co
```
Append to `.gitignore` (repo root):
```
# iOS local secrets
Pitchly/Secrets.xcconfig
```
In Xcode: Project ▸ Pitchly target ▸ Build Settings — set the `Pitchly` configuration file (Info ▸ Configurations) to `Secrets.xcconfig` for Debug, OR add the three keys to Info.plist as `$(SUPABASE_URL)` etc. (documented in Task 12).

- [ ] **Step 4: Build to verify it passes**

Run: `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -5`
Expected: PASS — `** BUILD SUCCEEDED **` (CoreLink resolves; template files gone).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "chore(ios): link PitchlyCore + supabase-swift, drop template

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 11: SwiftData cache (app target test)

**Files:** Create `Pitchly/Cache/CacheModels.swift`, `Pitchly/Cache/CacheStore.swift`, add Xcode unit-test target `PitchlyTests` with `CacheStoreTests.swift`

- [ ] **Step 1: Write the failing test**

Create the Xcode unit test target `PitchlyTests` (File ▸ New ▸ Target ▸ Unit Testing Bundle, host = Pitchly). Create `PitchlyTests/CacheStoreTests.swift`:
```swift
import Testing
import SwiftData
import PitchlyCore
@testable import Pitchly

@MainActor
@Test func cacheReplacesAndReadsScenarios() throws {
    let container = try ModelContainer(
        for: CachedScenario.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let store = CacheStore(context: container.mainContext)
    let s = Scenario(id: "sc1", slug: "x", title: "T", stage: .discovery,
                     difficulty: .easy, description: "d", sortOrder: 1)
    store.replaceScenarios([s])
    #expect(store.scenarios().map(\.id) == ["sc1"])
    store.replaceScenarios([])           // replace empties cache
    #expect(store.scenarios().isEmpty)
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `xcodebuild test -project Pitchly.xcodeproj -scheme Pitchly -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:PitchlyTests/CacheStoreTests 2>&1 | tail -8`
Expected: FAIL — `cannot find 'CachedScenario'` / `'CacheStore'`.

- [ ] **Step 3: Implement**

Create `Pitchly/Cache/CacheModels.swift`:
```swift
import Foundation
import SwiftData

@Model final class CachedScenario {
    @Attribute(.unique) var id: String
    var slug: String
    var title: String
    var stageRaw: String
    var difficultyRaw: String
    var detail: String
    var sortOrder: Int
    init(id: String, slug: String, title: String, stageRaw: String,
         difficultyRaw: String, detail: String, sortOrder: Int) {
        self.id = id; self.slug = slug; self.title = title; self.stageRaw = stageRaw
        self.difficultyRaw = difficultyRaw; self.detail = detail; self.sortOrder = sortOrder
    }
}
```

Create `Pitchly/Cache/CacheStore.swift`:
```swift
import Foundation
import SwiftData
import PitchlyCore

@MainActor
final class CacheStore {
    private let context: ModelContext
    init(context: ModelContext) { self.context = context }

    func replaceScenarios(_ scenarios: [Scenario]) {
        try? context.delete(model: CachedScenario.self)
        for s in scenarios {
            context.insert(CachedScenario(
                id: s.id, slug: s.slug, title: s.title, stageRaw: s.stage.rawValue,
                difficultyRaw: s.difficulty.rawValue, detail: s.description, sortOrder: s.sortOrder))
        }
        try? context.save()
    }

    func scenarios() -> [Scenario] {
        let rows = (try? context.fetch(FetchDescriptor<CachedScenario>(
            sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        return rows.compactMap { r in
            guard let st = Stage(rawValue: r.stageRaw),
                  let df = Difficulty(rawValue: r.difficultyRaw) else { return nil }
            return Scenario(id: r.id, slug: r.slug, title: r.title, stage: st,
                            difficulty: df, description: r.detail, sortOrder: r.sortOrder)
        }
    }
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `xcodebuild test -project Pitchly.xcodeproj -scheme Pitchly -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:PitchlyTests/CacheStoreTests 2>&1 | tail -8`
Expected: PASS — test succeeds.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(ios): SwiftData scenario cache + test

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 12: SupabaseGatewayLive + AppleSignIn + Config wiring

**Files:** Create `Pitchly/Support/SupabaseGatewayLive.swift`, `Pitchly/Support/AppleSignIn.swift`, modify `Pitchly/PitchlyApp.swift`, modify `Pitchly/Info.plist`

- [ ] **Step 1: Implement live gateway (verified by build + smoke; no unit test — it wraps the SDK)**

Create `Pitchly/Support/SupabaseGatewayLive.swift`:
```swift
import Foundation
import PitchlyCore
import Supabase

final class SupabaseGatewayLive: SupabaseGateway, @unchecked Sendable {
    private let client: SupabaseClient
    init(config: PitchlyConfig) {
        client = SupabaseClient(supabaseURL: config.supabaseURL, supabaseKey: config.supabaseAnonKey)
    }
    var currentUserID: String? { client.auth.currentSession?.user.id.uuidString.lowercased() }

    func signInWithApple(idToken: String, nonce: String) async throws {
        try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idToken, nonce: nonce))
    }
    func signOut() async throws { try await client.auth.signOut() }
    func currentAccessToken() async throws -> String { try await client.auth.session.accessToken }

    func fetchScenarios() async throws -> [Scenario] {
        try await client.from("scenarios").select().eq("is_active", value: true)
            .order("sort_order").execute().value
    }
    func fetchPersonas(scenarioID: String) async throws -> [Persona] {
        try await client.from("personas").select().eq("scenario_id", value: scenarioID).execute().value
    }
    func fetchHistory() async throws -> [SessionSummary] {
        try await client.from("sessions").select("id,scenario_id,persona_id,status,duration_seconds,created_at")
            .order("created_at", ascending: false).execute().value
    }
    func fetchScorecard(sessionID: String) async throws -> Scorecard? {
        let rows: [Scorecard] = try await client.from("scorecards").select()
            .eq("session_id", value: sessionID).limit(1).execute().value
        return rows.first
    }
    func fetchProgress() async throws -> ProgressSummary? {
        let rows: [ProgressSummary] = try await client.from("progress_summaries").select()
            .limit(1).execute().value
        return rows.first
    }
    func loadProfile() async throws -> Profile? {
        guard let uid = currentUserID else { return nil }
        let rows: [Profile] = try await client.from("profiles").select()
            .eq("id", value: uid).limit(1).execute().value
        return rows.first
    }
    func saveProfile(_ profile: Profile) async throws {
        try await client.from("profiles").upsert(profile).execute()
    }
}
```

Create `Pitchly/Support/AppleSignIn.swift`:
```swift
import AuthenticationServices
import CryptoKit
import Foundation

enum AppleSignIn {
    static func makeNonce(_ length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in chars.randomElement()! })
    }
    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
```

- [ ] **Step 2: Wire config + dependency container in PitchlyApp**

Replace `Pitchly/PitchlyApp.swift` entirely with:
```swift
import SwiftUI
import SwiftData
import PitchlyCore

@main
struct PitchlyApp: App {
    @State private var app: AppModel
    private let gateway: SupabaseGateway
    let container: ModelContainer

    init() {
        let dict: [String: String] = [
            "SUPABASE_URL": Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? "",
            "SUPABASE_ANON_KEY": Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String ?? "",
            "FUNCTIONS_BASE_URL": Bundle.main.object(forInfoDictionaryKey: "FUNCTIONS_BASE_URL") as? String ?? "",
        ]
        let liveOK = (try? PitchlyConfig(dict: dict)) != nil
        let gw: SupabaseGateway = liveOK
            ? SupabaseGatewayLive(config: try! PitchlyConfig(dict: dict))
            : FakeSupabaseGateway()
        self.gateway = gw
        self._app = State(initialValue: AppModel(gateway: gw))
        self.container = try! ModelContainer(
            for: CachedScenario.self,
            configurations: ModelConfiguration())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
        }
        .modelContainer(container)
    }
}
```
Add to `Pitchly/Info.plist` (Xcode ▸ Info tab ▸ add three rows): `SUPABASE_URL` = `$(SUPABASE_URL)`, `SUPABASE_ANON_KEY` = `$(SUPABASE_ANON_KEY)`, `FUNCTIONS_BASE_URL` = `$(FUNCTIONS_BASE_URL)`.

- [ ] **Step 3: Stub RootView so it builds**

Create `Pitchly/RootView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Text("Pitchly").task { await app.bootstrap() }
    }
}
```

- [ ] **Step 4: Build to verify**

Run: `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -5`
Expected: PASS — `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(ios): live Supabase gateway + Apple nonce + app DI/container

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 13: SwiftUI screens + RootView routing

**Files:** Create `Pitchly/Features/Auth/SignInView.swift`, `Onboarding/OnboardingView.swift`, `Catalog/CatalogView.swift`, `Catalog/ScenarioDetailView.swift`, `History/HistoryView.swift`, `Scorecard/ScorecardView.swift`, `Profile/ProfileView.swift`, `MainTabView.swift`; replace `Pitchly/RootView.swift`

(UI is not red-green unit-tested per the spec's testing strategy — it is verified by `xcodebuild build` + the manual smoke checklist in Task 14. Each view is small and consumes a `PitchlyCore` model.)

- [ ] **Step 1: Create the views**

`Pitchly/Features/Auth/SignInView.swift`:
```swift
import SwiftUI
import AuthenticationServices
import PitchlyCore

struct SignInView: View {
    @Environment(AppModel.self) private var app
    @State private var error: String?
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Pitchly").font(.largeTitle.bold())
            Text("Practice high-ticket closing. Get scored. Improve.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            SignInWithAppleButton(.signIn) { req in
                req.requestedScopes = [.fullName]
                req.nonce = AppleSignIn.sha256(currentNonce)
            } onCompletion: { result in
                Task { await handle(result) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }.padding(32)
    }
    @State private var currentNonce = AppleSignIn.makeNonce()
    private func handle(_ result: Result<ASAuthorization, Error>) async {
        guard case .success(let auth) = result,
              let cred = auth.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken,
              let token = String(data: tokenData, encoding: .utf8) else {
            error = "Sign in failed. Try again."; return
        }
        do { try await app.signInWithApple(idToken: token, nonce: currentNonce) }
        catch { self.error = "Sign in failed. Try again." }
    }
}
```

`Pitchly/Features/Onboarding/OnboardingView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var model: OnboardingModel
    init(gateway: SupabaseGateway) { _model = State(initialValue: OnboardingModel(gateway: gateway)) }
    var body: some View {
        Form {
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
```

`Pitchly/Features/Catalog/CatalogView.swift`:
```swift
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
                                    NavigationLink(value: s) {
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
            .navigationDestination(for: Scenario.self) { ScenarioDetailView(scenario: $0, gateway: gateway) }
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }
}
```

`Pitchly/Features/Catalog/ScenarioDetailView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct ScenarioDetailView: View {
    let scenario: Scenario
    let gateway: SupabaseGateway
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(scenario.title).font(.title2.bold())
            Text(scenario.description).foregroundStyle(.secondary)
            Label(scenario.stage.title, systemImage: "target")
            Label(scenario.difficulty.rawValue.capitalized, systemImage: "chart.bar")
            Spacer()
            // Live practice starts in Plan 2b. This screen is the entry point.
            Button { } label: { Text("Start Practice (Plan 2b)").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).disabled(true)
        }.padding().navigationTitle("Scenario")
    }
}
```

`Pitchly/Features/History/HistoryView.swift`:
```swift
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
```

`Pitchly/Features/Scorecard/ScorecardView.swift`:
```swift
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
                        ForEach(c.betterLines) { b in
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
```

`Pitchly/Features/Profile/ProfileView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        NavigationStack {
            Form {
                Button("Sign out", role: .destructive) {
                    Task { try? await app.signOut() }
                }
            }.navigationTitle("Profile")
        }
    }
}
```

`Pitchly/Features/MainTabView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct MainTabView: View {
    let gateway: SupabaseGateway
    var body: some View {
        TabView {
            CatalogView(gateway: gateway).tabItem { Label("Practice", systemImage: "mic") }
            HistoryView(gateway: gateway).tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
            ProfileView().tabItem { Label("Profile", systemImage: "person") }
        }
    }
}
```

Replace `Pitchly/RootView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Group {
            switch app.phase {
            case .loading: ProgressView()
            case .signedOut: SignInView()
            case .needsOnboarding: NavigationStack { OnboardingView(gateway: app.gateway) }
            case .ready: MainTabView(gateway: app.gateway)
            }
        }.task { await app.bootstrap() }
    }
}
```

- [ ] **Step 2: Build to verify it compiles**

Run: `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -5`
Expected: PASS — `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Full PitchlyCore regression**

Run: `cd PitchlyCore && swift test`
Expected: PASS — entire `PitchlyCore` suite green (no regressions from Tasks 1–9).

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat(ios): SwiftUI screens + root routing (non-voice core loop)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 14: Manual smoke checklist + run verification

**Files:** Create `docs/superpowers/plans/ios-2a-smoke-checklist.md`

- [ ] **Step 1: Build & launch in simulator**

Run: `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'platform=iOS Simulator,name=iPhone 16' build 2>&1 | tail -3`
Then launch the app in the iPhone 16 simulator from Xcode (▶). With no real Secrets.xcconfig the app uses `FakeSupabaseGateway` (empty seeds).

- [ ] **Step 2: Write the smoke checklist**

Create `docs/superpowers/plans/ios-2a-smoke-checklist.md`:
```markdown
# Pitchly iOS 2a — Manual Smoke Checklist (run before any TestFlight)

Run on an iPhone 16 simulator (Fake gateway) AND, once Secrets.xcconfig has real
hosted values + Sign in with Apple is provisioned, on a real device.

Fake gateway (simulator, no creds):
- [ ] App launches to the Sign in screen (no crash).
- [ ] Tapping Sign in with Apple in the simulator: the fake path signs in;
      app routes to Onboarding (no profile yet).
- [ ] Onboarding: pick a role + a deal-value range (and once with "Skip");
      Continue routes to the 3-tab shell.
- [ ] Practice tab: empty-state "Couldn't load / no scenarios" renders cleanly
      (Fake has no seeds) — no crash, pull-to-refresh works.
- [ ] Progress tab: empty state renders; no crash.
- [ ] Profile tab: Sign out returns to the Sign in screen.

Real hosted gateway (device, Secrets.xcconfig filled, backend Plan 1 deployed):
- [ ] Sign in with Apple completes; first run → Onboarding; profile persists
      (relaunch → goes straight to tabs).
- [ ] Practice tab lists seeded high-ticket-closing scenarios grouped by stage,
      sorted within a stage; Scenario detail opens.
- [ ] Progress tab shows real history + progress summary; tapping a scored
      session opens its Scorecard (dimensions/strengths/gaps/"say this instead").
- [ ] Offline: relaunch with airplane mode → cached scenarios still render
      (read-only); actions that need network degrade gracefully.
- [ ] No API keys in the built app (only the anon key + URLs); `Secrets.xcconfig`
      is git-ignored and not committed.
```

- [ ] **Step 3: Run the full automated suite (regression gate)**

Run:
```bash
cd PitchlyCore && swift test
cd .. && xcodebuild test -project Pitchly.xcodeproj -scheme Pitchly -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:PitchlyTests 2>&1 | tail -5
```
Expected: `PitchlyCore` suite all green; `PitchlyTests` (CacheStore) green.

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/plans/ios-2a-smoke-checklist.md
git commit -m "docs(ios): 2a manual smoke checklist + verification

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Self-Review (completed by plan author)

**Spec coverage (spec §3 client modules & §5 UX flow, §7 testing):** Auth gate → SignInView + AppModel (Tasks 6,13); Onboarding (role + deal-value, skippable) → OnboardingModel + OnboardingView (Tasks 7,13); Scenario Catalog grouped by stage → CatalogModel + CatalogView (Tasks 8,13); Scenario detail (Start Practice is the Plan 2b entry, intentionally disabled) (Task 13); History + progress trend → HistoryModel + Grade + HistoryView (Tasks 5,9,13); Scorecard (overall, dimensions, strengths/gaps, "say this instead") → ScorecardModel + ScorecardView (Tasks 9,13); 3-tab shell + Profile/sign-out (Task 13); server-as-source + offline cache → SwiftData CacheStore (Task 11); models match backend JSON incl. snake_case keys (Task 2); `start-session` contract (Bearer JWT, `{personaId}`) → StartSessionAPI (Task 3, consumed live in 2b); testing strategy honored — pure logic TDD'd via `swift test`, UI/SDK via build + manual smoke checklist (Task 14). **Out of scope by design (Plan 2b):** live voice call, audio engine, in-call state/timer/barge-in, scoring-transient Realtime subscription — Scenario detail's Start button is the disabled entry point.

**Placeholder scan:** no TBD/TODO; every code/test step has complete code and exact `swift`/`xcodebuild` commands with expected output. The `Secrets.xcconfig` `https:/$()/` is the standard xcconfig `//`-escaping idiom (not a placeholder). The disabled "Start Practice (Plan 2b)" button is an intentional, documented seam, not an incomplete step.

**Type consistency:** `SupabaseGateway` protocol method names/signatures are identical across `FakeSupabaseGateway` (Task 4), `SupabaseGatewayLive` (Task 12), and every model (Tasks 6–9). `Scenario`/`Persona`/`Scorecard`/`SessionSummary`/`ProgressSummary`/`Profile` field names + `CodingKeys` defined once (Task 2) and reused unchanged. `AppModel.Phase`, `CatalogModel.State`, `HistoryModel.State`, `ScorecardModel.State` enums are referenced consistently by the views (Task 13). `Grade.letter` bands match the backend rubric (htc.v1). `CacheStore.replaceScenarios/scenarios` names match between Task 11 test and impl.

No gaps; no fixes required.
