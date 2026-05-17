# Pitchly iOS — Plan 2b: Live Voice Roleplay — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the live voice roleplay loop to the Pitchly iOS app — tap "Start Practice" → real-time AI prospect call (Vapi SDK) → end call → poll scoring → show the existing Scorecard.

**Architecture:** All orchestration/state lives in `PitchlyCore` behind protocols (`VoiceCallController`, plus a new `fetchSessionStatus` gateway method) so it is unit-tested with `swift test` (no device). The Vapi iOS SDK and the SwiftUI call/scoring screens are thin adapters verified by `xcodebuild build` + a manual smoke checklist (live audio is not unit-testable, per the spec's testing strategy). Scoring completion is detected by **polling** `sessions.status` until terminal (Realtime is a documented future enhancement).

**Tech Stack:** Swift 6.2, Xcode 26.2, SwiftUI, Observation, Swift Testing, Vapi iOS SDK (isolated behind `VoiceCallController`), existing `PitchlyCore` + `supabase-swift`.

**Spec:** `docs/superpowers/specs/2026-05-16-pitchly-mvp-core-loop-design.md` (§3 LiveSession, §5 Live Session + Scoring-transient UX, §6 error handling, §7 manual-smoke testing, §9 vendor=Vapi).

**Builds on (already merged to `main`):** `PitchlyCore` (`SupabaseGateway` protocol + `FakeSupabaseGateway`; `StartSessionAPI.startSession(personaID:accessToken:) -> StartSessionResponse{sessionId,clientToken}`; `SessionStatus`; `Scenario`/`Persona`); app: `SupabaseGatewayLive`, `ScenarioDetailView{scenario,gateway}` (disabled "Start Practice (Plan 2b)" button), `ScorecardView(sessionID:gateway:)`, `scripts/add_packages.rb`, programmatic-pbxproj pattern.

**Backend contract (Plan 1, fixed):** `start-session` → `{sessionId, clientToken}`; vendor = **Vapi** (the `clientToken` is a Vapi web-call token); the Vapi server-side webhook drives `sessions.status` → `scoring` → `scored` (scorecard written) / `abandoned` / `failed`.

---

## Prerequisites

- Same env as Plan 2a (Xcode 26.2, Swift 6.2, iPhone 17 Pro sim, GitHub network, `xcodeproj` Ruby gem). Tasks 1–4 need only `swift`. Tasks 5–6 need `xcodebuild`. Live device verification (Task 7) needs your Apple Developer team + a real device + a hosted backend.

## File Structure

```
PitchlyCore/Sources/PitchlyCore/
  SupabaseGateway.swift           # MODIFY: + fetchSessionStatus(_:) on protocol & FakeSupabaseGateway
  VoiceCallController.swift       # NEW: VoiceCallState, VoiceCallController protocol, FakeVoiceCallController
  LiveSessionModel.swift          # NEW: @Observable phase machine (persona→token→start-session→call→scoring)
  ScoringWaitModel.swift          # NEW: @Observable polls fetchSessionStatus → Outcome
PitchlyCore/Tests/PitchlyCoreTests/
  SessionStatusGatewayTests.swift # NEW
  VoiceCallControllerTests.swift  # NEW
  LiveSessionModelTests.swift     # NEW
  ScoringWaitModelTests.swift     # NEW
Pitchly/Support/
  SupabaseGatewayLive.swift       # MODIFY: implement fetchSessionStatus
  VapiVoiceCallController.swift   # NEW: Vapi iOS SDK adapter (conforms to VoiceCallController)
  LiveDeps.swift                  # NEW: env-injected factory (StartSessionAPI + makeController)
Pitchly/
  PitchlyApp.swift                # MODIFY: inject LiveDeps into the environment
Pitchly/Features/LiveSession/
  LiveSessionView.swift           # NEW: in-call screen
  ScoringWaitView.swift           # NEW: scoring-transient screen → ScorecardView
Pitchly/Features/Catalog/
  ScenarioDetailView.swift        # MODIFY: enable Start Practice → LiveSessionView
scripts/add_packages.rb           # MODIFY: also add the Vapi iOS SDK package
docs/superpowers/plans/
  ios-2b-smoke-checklist.md       # NEW (Task 7)
```

**Boundaries:** Tasks 1–4 are pure `PitchlyCore` (no UIKit/SwiftUI/SDK) → `swift test`. The Vapi SDK lives only in `VapiVoiceCallController` (app target). Dependencies: Task 3 needs Tasks 1+2; Task 4 needs Task 1; Tasks 1,2 are independent; Tasks 5,6,7 are sequential/coupled (Xcode/SDK/UI). Note: adding `fetchSessionStatus` to the protocol (Task 1) makes the **app** target stop compiling until Task 5 adds it to `SupabaseGatewayLive`; that is expected — `PitchlyCore`'s `swift test` stays green throughout (it does not compile the app target).

---

### Task 1: Gateway `fetchSessionStatus`

**Files:** Modify `PitchlyCore/Sources/PitchlyCore/SupabaseGateway.swift`; Create `PitchlyCore/Tests/PitchlyCoreTests/SessionStatusGatewayTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/SessionStatusGatewayTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@Test func fakeSessionStatusQueuePopsThenRepeatsLast() async throws {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring, .scoring, .scored]
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
    #expect(try await g.fetchSessionStatus("s1") == .scored)
    #expect(try await g.fetchSessionStatus("s1") == .scored)   // repeats last
}

@Test func fakeSessionStatusDefaultsScoring() async throws {
    let g = FakeSupabaseGateway()
    #expect(try await g.fetchSessionStatus("s1") == .scoring)
}

@Test func fakeSessionStatusErrorInjection() async {
    let g = FakeSupabaseGateway(); g.errorNext = true
    await #expect(throws: Error.self) { _ = try await g.fetchSessionStatus("s1") }
}
```

- [ ] **Step 2: Run to verify it fails**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test --filter SessionStatusGatewayTests`
Expected: FAIL — `value of type 'FakeSupabaseGateway' has no member 'fetchSessionStatus'`.

- [ ] **Step 3: Implement**

In `PitchlyCore/Sources/PitchlyCore/SupabaseGateway.swift`, add to the `SupabaseGateway` protocol (after `func fetchScorecard(...)`):
```swift
    func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus
```
In `FakeSupabaseGateway`, add a stored property next to the other seeds (e.g. after `public var progressSeed: ProgressSummary?`):
```swift
    public var sessionStatusQueue: [SessionStatus] = []
    private var _lastStatus: SessionStatus = .scoring
```
And add the method (alongside the other `fetch*` methods):
```swift
    public func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus {
        try guardError()
        if !sessionStatusQueue.isEmpty { _lastStatus = sessionStatusQueue.removeFirst() }
        return _lastStatus
    }
```

- [ ] **Step 4: Run to verify it passes**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test`
Expected: PASS — full suite (32 prior + 3 new = 35), 0 failures. (SourceKit cross-file `No such module 'Testing'` is an editor artifact; `swift test` is the gate.)

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add PitchlyCore/Sources/PitchlyCore/SupabaseGateway.swift PitchlyCore/Tests/PitchlyCoreTests/SessionStatusGatewayTests.swift
git commit -m "feat(ios): SupabaseGateway.fetchSessionStatus + fake support

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 2: `VoiceCallController` protocol + Fake

**Files:** Create `PitchlyCore/Sources/PitchlyCore/VoiceCallController.swift`, `PitchlyCore/Tests/PitchlyCoreTests/VoiceCallControllerTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/VoiceCallControllerTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@MainActor
@Test func fakeControllerStartActivatesThenEnds() async throws {
    let c = FakeVoiceCallController()
    var seen: [VoiceCallState] = []
    c.onState = { seen.append($0) }
    try await c.start(clientToken: "tok")
    #expect(seen == [.connecting, .active])
    #expect(c.lastToken == "tok")
    await c.end()
    #expect(seen == [.connecting, .active, .ended])
}

@MainActor
@Test func fakeControllerCanSimulateFailure() async throws {
    let c = FakeVoiceCallController()
    var seen: [VoiceCallState] = []
    c.onState = { seen.append($0) }
    try await c.start(clientToken: "t")
    c.emit(.failed)
    #expect(seen.last == .failed)
}

@MainActor
@Test func fakeControllerStartCanThrow() async {
    let c = FakeVoiceCallController()
    c.startError = true
    await #expect(throws: Error.self) { try await c.start(clientToken: "t") }
}
```

- [ ] **Step 2: Run to verify it fails**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test --filter VoiceCallControllerTests`
Expected: FAIL — `cannot find 'FakeVoiceCallController'` / `VoiceCallState`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/VoiceCallController.swift`:
```swift
import Foundation

public enum VoiceCallState: Equatable, Sendable {
    case connecting, active, ended, failed
}

public struct VoiceCallError: Error, Equatable { public let message: String
    public init(message: String) { self.message = message } }

/// Abstracts the voice-vendor SDK so session orchestration is unit-testable.
@MainActor
public protocol VoiceCallController: AnyObject {
    var onState: ((VoiceCallState) -> Void)? { get set }
    func start(clientToken: String) async throws
    func end() async
}

/// Deterministic controller for tests/previews/pre-SDK dev.
@MainActor
public final class FakeVoiceCallController: VoiceCallController {
    public init() {}
    public var onState: ((VoiceCallState) -> Void)?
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
    public func emit(_ s: VoiceCallState) { onState?(s) }
}
```

- [ ] **Step 4: Run to verify it passes**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test`
Expected: PASS — 35 + 3 = 38, 0 failures.

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add PitchlyCore/Sources/PitchlyCore/VoiceCallController.swift PitchlyCore/Tests/PitchlyCoreTests/VoiceCallControllerTests.swift
git commit -m "feat(ios): VoiceCallController protocol + deterministic fake

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 3: `LiveSessionModel`

**Files:** Create `PitchlyCore/Sources/PitchlyCore/LiveSessionModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/LiveSessionModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/LiveSessionModelTests.swift`:
```swift
import Testing
import Foundation
@testable import PitchlyCore

private struct StubTransport: HTTPTransport {
    let body: String
    let code: Int
    func send(_ request: URLRequest) async throws -> (Data, Int) { (Data(body.utf8), code) }
}
private func model(gateway: FakeSupabaseGateway, code: Int = 200,
                   controller: FakeVoiceCallController) -> LiveSessionModel {
    let api = StartSessionAPI(
        baseURL: URL(string: "https://x.functions.supabase.co")!,
        transport: StubTransport(body: #"{"sessionId":"sess1","clientToken":"ct"}"#, code: code))
    let scn = Scenario(id: "sc1", slug: "x", title: "T", stage: .discovery,
                       difficulty: .easy, description: "d", sortOrder: 1)
    return LiveSessionModel(scenario: scn, gateway: gateway, api: api, controller: controller)
}
private func gatewayWithPersona() -> FakeSupabaseGateway {
    let g = FakeSupabaseGateway()
    g.personasSeed = [Persona(id: "p1", scenarioID: "sc1", name: "Jordan",
                              voiceID: "v", systemPrompt: "BE", difficulty: .easy)]
    return g
}

@MainActor
@Test func beginReachesInCallThenEndScores() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let c = FakeVoiceCallController()
    let m = model(gateway: g, controller: c)
    await m.begin()
    #expect(m.phase == .inCall)
    await m.endCall()
    #expect(m.phase == .scoring("sess1"))
}

@MainActor
@Test func beginFailsWhenNoPersona() async {
    let g = FakeSupabaseGateway()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, controller: FakeVoiceCallController())
    await m.begin()
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func beginFailsOnStartSession401() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, code: 401, controller: FakeVoiceCallController())
    await m.begin()
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func controllerFailureMovesToFailed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let c = FakeVoiceCallController()
    let m = model(gateway: g, controller: c)
    await m.begin()
    c.emit(.failed)
    guard case .failed = m.phase else { Issue.record("expected failed"); return }
}

@MainActor
@Test func softTargetTracksElapsed() async {
    let g = gatewayWithPersona()
    try? await g.signInWithApple(idToken: "i", nonce: "n")
    let m = model(gateway: g, controller: FakeVoiceCallController())
    m.softTargetSeconds = 3
    await m.begin()
    m.advanceClock(seconds: 2); #expect(m.overSoftTarget == false)
    m.advanceClock(seconds: 1); #expect(m.overSoftTarget == true)
}
```

- [ ] **Step 2: Run to verify it fails**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test --filter LiveSessionModelTests`
Expected: FAIL — `cannot find 'LiveSessionModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/LiveSessionModel.swift`:
```swift
import Foundation
import Observation

@MainActor
@Observable
public final class LiveSessionModel {
    public enum Phase: Equatable {
        case idle, starting, connecting, inCall, ending, scoring(String), failed(String)
    }
    public private(set) var phase: Phase = .idle
    public private(set) var elapsed: Int = 0
    public var softTargetSeconds = 480
    public var overSoftTarget: Bool { elapsed >= softTargetSeconds }

    private let scenario: Scenario
    private let gateway: SupabaseGateway
    private let api: StartSessionAPI
    private let controller: VoiceCallController
    private var sessionID: String?

    public init(scenario: Scenario, gateway: SupabaseGateway,
                api: StartSessionAPI, controller: VoiceCallController) {
        self.scenario = scenario
        self.gateway = gateway
        self.api = api
        self.controller = controller
    }

    public func begin() async {
        phase = .starting
        do {
            let personas = try await gateway.fetchPersonas(scenarioID: scenario.id)
            guard let persona = personas.first else {
                phase = .failed("No prospect is configured for this scenario."); return
            }
            let token = try await gateway.currentAccessToken()
            let resp = try await api.startSession(personaID: persona.id, accessToken: token)
            sessionID = resp.sessionId
            controller.onState = { [weak self] state in self?.handle(state) }
            phase = .connecting
            try await controller.start(clientToken: resp.clientToken)
        } catch {
            phase = .failed("Couldn't start the call. Try again.")
        }
    }

    private func handle(_ state: VoiceCallState) {
        switch state {
        case .connecting: if phase != .inCall { phase = .connecting }
        case .active: phase = .inCall
        case .ended: phase = sessionID.map(Phase.scoring) ?? .failed("Call ended unexpectedly.")
        case .failed: phase = .failed("The call dropped. Your progress wasn't scored.")
        }
    }

    public func endCall() async {
        guard case .inCall = phase else { await controller.end(); return }
        phase = .ending
        await controller.end()
        // controller emits .ended → handle() sets .scoring(sessionID)
        if case .ending = phase, let id = sessionID { phase = .scoring(id) }
    }

    /// Production drives this from a 1-second Task; tests call it directly.
    public func advanceClock(seconds: Int = 1) { elapsed += max(0, seconds) }
}
```

- [ ] **Step 4: Run to verify it passes**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test`
Expected: PASS — 38 + 5 = 43, 0 failures.

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add PitchlyCore/Sources/PitchlyCore/LiveSessionModel.swift PitchlyCore/Tests/PitchlyCoreTests/LiveSessionModelTests.swift
git commit -m "feat(ios): LiveSessionModel phase machine (persona→start→call→scoring)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 4: `ScoringWaitModel`

**Files:** Create `PitchlyCore/Sources/PitchlyCore/ScoringWaitModel.swift`, `PitchlyCore/Tests/PitchlyCoreTests/ScoringWaitModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PitchlyCore/Tests/PitchlyCoreTests/ScoringWaitModelTests.swift`:
```swift
import Testing
@testable import PitchlyCore

@MainActor
private func wait(_ g: FakeSupabaseGateway, maxWaitSeconds: Int = 120) -> ScoringWaitModel {
    ScoringWaitModel(sessionID: "s1", gateway: g,
                     pollEverySeconds: 2, maxWaitSeconds: maxWaitSeconds,
                     sleep: { _ in })   // instant in tests
}

@MainActor
@Test func scoresAfterPolling() async {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring, .scoring, .scored]
    let m = wait(g)
    await m.run()
    #expect(m.outcome == .scored("s1"))
}

@MainActor
@Test func abandonedAndFailedTerminate() async {
    let g1 = FakeSupabaseGateway(); g1.sessionStatusQueue = [.abandoned]
    let m1 = wait(g1); await m1.run(); #expect(m1.outcome == .abandoned)
    let g2 = FakeSupabaseGateway(); g2.sessionStatusQueue = [.failed]
    let m2 = wait(g2); await m2.run(); #expect(m2.outcome == .failed)
}

@MainActor
@Test func timesOutWhenNeverScored() async {
    let g = FakeSupabaseGateway()
    g.sessionStatusQueue = [.scoring]   // repeats forever
    let m = wait(g, maxWaitSeconds: 4)  // 2 polls then timeout
    await m.run()
    #expect(m.outcome == .timedOut)
}
```

- [ ] **Step 2: Run to verify it fails**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test --filter ScoringWaitModelTests`
Expected: FAIL — `cannot find 'ScoringWaitModel'`.

- [ ] **Step 3: Implement**

Create `PitchlyCore/Sources/PitchlyCore/ScoringWaitModel.swift`:
```swift
import Foundation
import Observation

@MainActor
@Observable
public final class ScoringWaitModel {
    public enum Outcome: Equatable { case waiting, scored(String), abandoned, failed, timedOut }
    public private(set) var outcome: Outcome = .waiting

    private let sessionID: String
    private let gateway: SupabaseGateway
    private let pollEverySeconds: Int
    private let maxWaitSeconds: Int
    private let sleep: @Sendable (Int) async -> Void

    public init(sessionID: String, gateway: SupabaseGateway,
                pollEverySeconds: Int = 2, maxWaitSeconds: Int = 120,
                sleep: @escaping @Sendable (Int) async -> Void
                    = { try? await Task.sleep(for: .seconds($0)) }) {
        self.sessionID = sessionID
        self.gateway = gateway
        self.pollEverySeconds = pollEverySeconds
        self.maxWaitSeconds = maxWaitSeconds
        self.sleep = sleep
    }

    public func run() async {
        var waited = 0
        while true {
            let status = (try? await gateway.fetchSessionStatus(sessionID)) ?? .scoring
            switch status {
            case .scored: outcome = .scored(sessionID); return
            case .abandoned: outcome = .abandoned; return
            case .failed: outcome = .failed; return
            default:
                if waited >= maxWaitSeconds { outcome = .timedOut; return }
                await sleep(pollEverySeconds)
                waited += pollEverySeconds
            }
        }
    }
}
```

- [ ] **Step 4: Run to verify it passes**

`cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test`
Expected: PASS — 43 + 4 = 47, 0 failures.

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add PitchlyCore/Sources/PitchlyCore/ScoringWaitModel.swift PitchlyCore/Tests/PitchlyCoreTests/ScoringWaitModelTests.swift
git commit -m "feat(ios): ScoringWaitModel (poll session status to terminal)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 5: Vapi SDK + `VapiVoiceCallController` + `SupabaseGatewayLive.fetchSessionStatus`

**Files:** Modify `scripts/add_packages.rb`; Create `Pitchly/Support/VapiVoiceCallController.swift`; Modify `Pitchly/Support/SupabaseGatewayLive.swift`. (App target; verified by `xcodebuild build`.)

- [ ] **Step 1: Add `fetchSessionStatus` to the live gateway**

In `Pitchly/Support/SupabaseGatewayLive.swift`, add (matching the file's existing supabase-swift call style — reconcile against the resolved SDK if signatures differ):
```swift
    func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus {
        struct Row: Decodable { let status: SessionStatus }
        let row: Row = try await client.from("sessions")
            .select("status").eq("id", value: sessionID).single().execute().value
        return row.status
    }
```

- [ ] **Step 2: Add the Vapi iOS SDK package**

Confirm the Vapi iOS SDK SwiftPM URL + product first:
`git ls-remote https://github.com/VapiAI/ios HEAD 2>&1 | head -1`
(If that repo/URL is wrong, find the correct Vapi iOS SDK SwiftPM repo from Vapi's docs; do NOT guess silently — if it cannot be resolved, STOP with `STATUS: BLOCKED — Vapi iOS SDK SwiftPM repo not resolvable: <evidence>`.)

Append to `scripts/add_packages.rb` (before `project.save`), mirroring the existing remote-package block, using the confirmed URL/product (reference values shown — correct them to the SDK's real product name if different):
```ruby
vapi_url = 'https://github.com/VapiAI/ios'
unless root.package_references.any? { |r| r.is_a?(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference) && r.repositoryURL == vapi_url }
  vref = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  vref.repositoryURL = vapi_url
  vref.requirement = { 'kind' => 'upToNextMajorVersion', 'minimumVersion' => '1.0.0' }
  root.package_references << vref
  vdep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  vdep.product_name = 'Vapi'
  vdep.package = vref
  target.package_product_dependencies << vdep
  bf = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = vdep
  target.frameworks_build_phase.files << bf
end
```
Run: `cd /Users/nadeemzafar/Pitchly && ruby scripts/add_packages.rb && xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -resolvePackageDependencies 2>&1 | tail -3`
Expected: resolves the Vapi package (alongside PitchlyCore + supabase-swift). If the gem API errors, `STATUS: BLOCKED — <exact ruby error>`.

- [ ] **Step 3: Implement the adapter**

Create `Pitchly/Support/VapiVoiceCallController.swift`. It MUST conform to `PitchlyCore.VoiceCallController` (`@MainActor`, `var onState`, `start(clientToken:) async throws`, `end() async`). Use this REFERENCE, but reconcile every Vapi-SDK call against the actually-resolved SDK source under `~/Library/Developer/Xcode/DerivedData/Pitchly-*/SourcePackages/checkouts/` so it COMPILES (the `clientToken` from our backend is a Vapi web-call token — find the SDK API that joins/starts a call from that token; map the SDK's call lifecycle events → `VoiceCallState`):
```swift
import Foundation
import PitchlyCore
import Vapi

@MainActor
final class VapiVoiceCallController: VoiceCallController {
    var onState: ((VoiceCallState) -> Void)?
    private var vapi: Vapi?
    private var task: Task<Void, Never>?

    func start(clientToken: String) async throws {
        onState?(.connecting)
        let vapi = Vapi(publicKey: clientToken)   // RECONCILE: correct init/auth for a web-call token
        self.vapi = vapi
        task = Task { [weak self] in
            for await event in vapi.eventPublisher.values {   // RECONCILE: real event stream API
                await MainActor.run {
                    switch event {
                    case .callDidStart: self?.onState?(.active)
                    case .callDidEnd:   self?.onState?(.ended)
                    case .error:        self?.onState?(.failed)
                    default: break
                    }
                }
            }
        }
        try await vapi.start(assistantId: clientToken)   // RECONCILE: correct "join call with token" call
    }

    func end() async {
        await vapi?.stop()                                // RECONCILE: correct stop API
        task?.cancel()
        onState?(.ended)
    }
}
```
If the SDK genuinely cannot be reconciled to satisfy the protocol, `STATUS: BLOCKED — <exact compiler error + the Vapi symbol you could not map>`.

- [ ] **Step 4: Build to verify**

`cd /Users/nadeemzafar/Pitchly && xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -6`
Expected: `** BUILD SUCCEEDED **`. Then regression: `cd PitchlyCore && swift test 2>&1 | tail -1` → 47 passed.

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add -A
git commit -m "feat(ios): Vapi SDK + VapiVoiceCallController + live gateway fetchSessionStatus

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 6: SwiftUI live-call + scoring screens + enable Start Practice

**Files:** Create `Pitchly/Support/LiveDeps.swift`, `Pitchly/Features/LiveSession/LiveSessionView.swift`, `Pitchly/Features/LiveSession/ScoringWaitView.swift`; Modify `Pitchly/PitchlyApp.swift`, `Pitchly/Features/Catalog/ScenarioDetailView.swift`. (Verified by `xcodebuild build` + Task 7 smoke.)

- [ ] **Step 1: Dependency factory injected via environment**

Create `Pitchly/Support/LiveDeps.swift`:
```swift
import SwiftUI
import PitchlyCore

struct LiveDeps {
    let api: StartSessionAPI
    let makeController: @MainActor () -> VoiceCallController
}

private struct LiveDepsKey: EnvironmentKey {
    static let defaultValue = LiveDeps(
        api: StartSessionAPI(baseURL: URL(string: "https://invalid.local")!,
                             transport: URLSessionTransport()),
        makeController: { FakeVoiceCallController() })
}
extension EnvironmentValues {
    var liveDeps: LiveDeps {
        get { self[LiveDepsKey.self] } set { self[LiveDepsKey.self] = newValue }
    }
}
```

In `Pitchly/PitchlyApp.swift`, inside `init()` after the `gateway` is chosen, build the deps and inject them. Add a stored `let liveDeps: LiveDeps` and set:
```swift
        let functionsBase = (try? PitchlyConfig(dict: dict))?.functionsBaseURL
            ?? URL(string: "https://invalid.local")!
        let useFake = (try? PitchlyConfig(dict: dict)) == nil
        liveDeps = LiveDeps(
            api: StartSessionAPI(baseURL: functionsBase, transport: URLSessionTransport()),
            makeController: { useFake ? FakeVoiceCallController() : VapiVoiceCallController() })
```
and in `body`, add `.environment(\.liveDeps, liveDeps)` to `RootView()` (next to `.environment(app)`).

- [ ] **Step 2: Live-call + scoring views**

Create `Pitchly/Features/LiveSession/LiveSessionView.swift`:
```swift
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
```

Create `Pitchly/Features/LiveSession/ScoringWaitView.swift`:
```swift
import SwiftUI
import PitchlyCore

struct ScoringWaitView: View {
    let sessionID: String
    let gateway: SupabaseGateway
    @Environment(\.dismiss) private var dismiss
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
```

- [ ] **Step 3: Enable Start Practice**

In `Pitchly/Features/Catalog/ScenarioDetailView.swift`, replace the disabled button:
```swift
            Button { } label: { Text("Start Practice (Plan 2b)").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).disabled(true)
```
with a navigation link:
```swift
            NavigationLink {
                LiveSessionView(scenario: scenario, gateway: gateway)
            } label: {
                Text("Start Practice").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
```

- [ ] **Step 4: Build to verify**

`cd /Users/nadeemzafar/Pitchly && xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build 2>&1 | tail -6`
Expected: `** BUILD SUCCEEDED **`. SwiftUI/Observation compile nuances may need minimal `@Bindable`/typing fixes (no behavior change) — same latitude as Plan 2a Task 13; `STATUS: BLOCKED — <exact error>` only if unresolvable. Then `cd PitchlyCore && swift test 2>&1 | tail -1` → 47 passed.

- [ ] **Step 5: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add -A
git commit -m "feat(ios): live-call + scoring screens, enable Start Practice

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 7: Manual smoke checklist + final regression

**Files:** Create `docs/superpowers/plans/ios-2b-smoke-checklist.md`

- [ ] **Step 1: Final automated regression**

```bash
cd /Users/nadeemzafar/Pitchly/PitchlyCore && swift test 2>&1 | tail -1
cd /Users/nadeemzafar/Pitchly && xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build 2>&1 | tail -3
xcrun simctl boot "iPhone 17 Pro" 2>/dev/null; APP=$(find ~/Library/Developer/Xcode/DerivedData/Pitchly-*/Build/Products/Debug-iphonesimulator -maxdepth 1 -name 'Pitchly.app' | head -1); xcrun simctl install "iPhone 17 Pro" "$APP"; xcrun simctl launch "iPhone 17 Pro" "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"; sleep 6; (ls ~/Library/Logs/DiagnosticReports/Pitchly-* 2>/dev/null && echo CRASH || echo "launched OK")
```
Expected: `swift test` 47 passed; `** BUILD SUCCEEDED **`; "launched OK".

- [ ] **Step 2: Write the checklist**

Create `docs/superpowers/plans/ios-2b-smoke-checklist.md`:
```markdown
# Pitchly iOS 2b — Live Voice Manual Smoke Checklist

Automated: PitchlyCore unit suite green (incl. live-session/scoring models);
app builds (generic iOS + iPhone 17 Pro sim) and launches crash-free.

## Simulator, Fake controller (no creds — uses FakeVoiceCallController)
- [ ] Scenario detail → "Start Practice" → "Connecting…" then the in-call
      screen; timer runs; "End Call" → "Analyzing your call…" → (fake status
      poll) → Scorecard (or abandoned/failed/timeout message). No crash.

## Real device (Apple Developer team; Secrets.xcconfig filled; backend deployed)
- [ ] First Start Practice prompts microphone permission; denying shows a
      clear message and does not crash.
- [ ] Real-time call: you hear the AI prospect; you can interrupt (barge-in);
      latency acceptable; "Listening/Connecting" states reflect reality.
- [ ] Soft target (~8 min): a gentle "you can wrap up" hint appears; there is
      NO hard cutoff.
- [ ] End Call → "Analyzing…" → Scorecard appears within ~30s.
- [ ] Too-short call (end immediately) → "too short to score" (abandoned).
- [ ] Backgrounding/incoming call/airplane-mode mid-call → graceful end →
      either scored or a clear message; no stuck/orphaned UI.
- [ ] No API keys in the built app; `Secrets.xcconfig` git-ignored.

## Deferred (documented future work)
- Realtime push for scoring completion (currently polling every 2s, 120s cap).
- In-call barge-in fidelity / network-drop reconnect tuning.
```

- [ ] **Step 3: Commit**

```bash
cd /Users/nadeemzafar/Pitchly
git add docs/superpowers/plans/ios-2b-smoke-checklist.md
git commit -m "docs(ios): 2b live-voice smoke checklist + final regression

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Self-Review (completed by plan author)

**Spec coverage (MVP spec §3/§5/§6/§7/§9 live-voice):** in-call screen + state/timer/barge-in/no-hard-cutoff → `LiveSessionModel` + `LiveSessionView` (Tasks 3,6); start-session→vendor call with `clientToken` → `LiveSessionModel.begin` + `VapiVoiceCallController` (Tasks 3,5); vendor=Vapi isolated behind `VoiceCallController` (Tasks 2,5; §9); scoring-transient → Scorecard → `ScoringWaitModel`/`ScoringWaitView` reusing the Plan 2a `ScorecardView` (Tasks 4,6); error/abandoned/failed/timeout handling → `LiveSessionModel`/`ScoringWaitModel` phases + UI messages (Tasks 3,4,6; §6); testing strategy — pure orchestration unit-tested via `swift test`, audio/SDK/UI via build + manual smoke (Tasks 1–4 vs 5–7; §7). Scoring detected by polling (Realtime documented as future enhancement — §6 allowed a foreground-poll fallback). Out of scope (correctly): real-call analysis, team features (later phases).

**Placeholder scan:** no TBD/TODO. The Vapi-SDK `// RECONCILE:` markers are explicit, bounded reconciliation instructions against the resolved SDK with a `STATUS: BLOCKED — <exact error>` contingency — the same approach proven for `supabase-swift` in Plan 2a (a concrete approach + contingency, not an unfilled placeholder). Every pure step has complete code + exact commands/expected counts.

**Type consistency:** verified against the merged `main` API — `StartSessionAPI(baseURL:transport:)` + `startSession(personaID:accessToken:) -> StartSessionResponse{sessionId,clientToken}`; `SupabaseGateway` (+ new `fetchSessionStatus(_:) -> SessionStatus`) used identically by `FakeSupabaseGateway`, `SupabaseGatewayLive`, `LiveSessionModel`, `ScoringWaitModel`; `SessionStatus` cases (`scoring/scored/abandoned/failed`); `Scenario`/`Persona` initializers; `ScorecardView(sessionID:gateway:)` and `ScenarioDetailView{scenario,gateway}` match Plan 2a. `VoiceCallController`/`VoiceCallState`/`FakeVoiceCallController` and `LiveSessionModel.Phase`/`ScoringWaitModel.Outcome` are defined once and consumed consistently across tasks and views.

No gaps; no fixes required.
