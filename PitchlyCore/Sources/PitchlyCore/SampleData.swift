import Foundation

/// Stub HTTP transport that always returns a valid `StartSessionResponse`
/// JSON payload for offline/fake mode. Never touches the network.
public struct FakeStartSessionTransport: HTTPTransport, Sendable {
    public init() {}
    public func send(_ request: URLRequest) async throws -> (Data, Int) {
        let json = #"{"sessionId":"sample-session","clientToken":"sample-client-token"}"#
        return (Data(json.utf8), 200)
    }
}

/// Bundled sample content so the app is fully usable offline (no backend
/// credentials). Powers the FAKE gateway path; not used when real Supabase
/// credentials are configured.
public enum SampleData {
    /// Single source of truth for the offline session identifier. Every piece
    /// of seeded data that references a session key must use this constant so
    /// the scorecard lookup and `startSession` response stay in sync.
    public static let sessionID = "sample-session"
    public static let scenarios: [Scenario] = [
        Scenario(
            id: "sample-discovery-warm",
            slug: "htc-discovery-warm-inbound",
            title: "Warm Inbound Discovery",
            stage: .discovery,
            difficulty: .easy,
            description: "A founder booked a call after your webinar. Uncover the pain, budget, and timeline behind their high-ticket coaching interest.",
            sortOrder: 1
        ),
        Scenario(
            id: "sample-pitch-tailored",
            slug: "htc-pitch-tailored-offer",
            title: "Tailored Offer Pitch",
            stage: .pitch,
            difficulty: .medium,
            description: "You've run discovery. Now present a $25k done-with-you program framed to the prospect's exact stated goals.",
            sortOrder: 2
        ),
        Scenario(
            id: "sample-objection-price",
            slug: "htc-objection-too-expensive",
            title: "\"It's Too Expensive\"",
            stage: .objection,
            difficulty: .hard,
            description: "The prospect loves the outcome but stalls on price. Reframe value and isolate the real objection without discounting.",
            sortOrder: 3
        ),
        Scenario(
            id: "sample-price-close",
            slug: "htc-price-and-close",
            title: "Price & Close",
            stage: .price_close,
            difficulty: .hard,
            description: "All concerns handled. Deliver the price with confidence and ask for the commitment on a high-ticket close.",
            sortOrder: 4
        ),
        Scenario(
            id: "sample-followup-noshow",
            slug: "htc-followup-after-noshow",
            title: "Follow-up After No-Show",
            stage: .follow_up,
            difficulty: .medium,
            description: "Your hot prospect ghosted the close call. Re-engage, rebuild urgency, and rebook without sounding desperate.",
            sortOrder: 5
        ),
    ]

    public static let personas: [Persona] = scenarios.map { scenario in
        Persona(
            id: "persona-\(scenario.id)",
            scenarioID: scenario.id,
            name: SampleData.personaName(for: scenario.stage),
            voiceID: "voice_warm_pro",
            systemPrompt: "You are \(SampleData.personaName(for: scenario.stage)), a skeptical but reachable high-ticket buyer for the \"\(scenario.title)\" scenario. Stay in character, push back realistically, and only commit when genuinely convinced.",
            difficulty: scenario.difficulty
        )
    }

    public static let scorecard: Scorecard = Scorecard(
        id: "sample-scorecard",
        sessionID: sessionID,
        overall: 84,
        letter: "B+",
        dimensions: [
            ScoreDimension(key: "rapport", label: "Rapport & Frame Control",
                           score: 86, weight: 0.15,
                           evidenceQuote: "\"Before we dive in, tell me what made today the right time to talk.\"",
                           tsMs: 8200),
            ScoreDimension(key: "discovery", label: "Discovery Depth",
                           score: 80, weight: 0.20,
                           evidenceQuote: "\"What's it costing you every month you stay stuck here?\"",
                           tsMs: 41200),
            ScoreDimension(key: "value", label: "Value Articulation",
                           score: 88, weight: 0.20,
                           evidenceQuote: "\"So the program pays for itself the first time you close one of these.\"",
                           tsMs: 96300),
            ScoreDimension(key: "objection", label: "Objection Handling",
                           score: 82, weight: 0.20,
                           evidenceQuote: "\"Totally fair — is it the price itself, or whether this will actually work for you?\"",
                           tsMs: 158400),
            ScoreDimension(key: "close", label: "Closing & Commitment",
                           score: 83, weight: 0.15,
                           evidenceQuote: "\"Sounds like this is the right fit — do you want to get started today?\"",
                           tsMs: 221700),
            ScoreDimension(key: "control", label: "Call Control & Pacing",
                           score: 84, weight: 0.10,
                           evidenceQuote: "\"Let's park that for one second and come back to it — I promise we will.\"",
                           tsMs: 130500),
        ],
        strengths: [
            "Strong opening frame: you set the agenda before the prospect could take control.",
            "Quantified the cost of inaction, which made the price feel small by comparison.",
            "Isolated the real objection instead of immediately discounting.",
        ],
        gaps: [
            "Asked for the close a beat late — the buying signal came ~30s earlier.",
            "Talked over the prospect twice during the value pitch.",
        ],
        betterLines: [
            BetterLine(tsMs: 158400,
                       youSaid: "I get that it's a lot of money, but it's really worth it.",
                       suggested: "Totally fair — is it the price itself, or whether this will actually work for you?",
                       why: "Splitting the objection isolates the real blocker instead of arguing value blindly."),
            BetterLine(tsMs: 205000,
                       youSaid: "So yeah, let me know if you want to think about it.",
                       suggested: "It sounds like this is exactly what you need — should we get you started today?",
                       why: "Assumptive close on a clear buying signal beats inviting a stall."),
        ],
        summary: "Confident, well-structured call. Discovery and value were strong; tighten the close timing and stop stepping on the prospect during the pitch and this is an A.",
        rubricVersion: "htc.v1",
        modelVersion: "claude-opus-4-7",
        createdAt: Date(timeIntervalSince1970: 1_747_440_000)
    )

    private static func personaName(for stage: Stage) -> String {
        switch stage {
        case .discovery: return "Jordan Reyes"
        case .pitch: return "Priya Anand"
        case .objection: return "Marcus Webb"
        case .price_close: return "Dana Kowalski"
        case .follow_up: return "Sam Okafor"
        }
    }

    /// A `StartSessionAPI` wired to the offline stub transport.
    /// The stub always returns `sessionId == SampleData.sessionID` and a
    /// non-empty `clientToken` without touching the network.
    public static var fakeStartSessionAPI: StartSessionAPI {
        StartSessionAPI(
            baseURL: URL(string: "https://sample.local")!,
            transport: FakeStartSessionTransport()
        )
    }

    /// A FakeSupabaseGateway pre-seeded so the documented offline core loop
    /// works: browse catalog → open scenario → Start Practice → fake call →
    /// scoring resolves to this scorecard.
    public static func makeSeededFakeGateway() -> FakeSupabaseGateway {
        let g = FakeSupabaseGateway()
        g.userIDSeed = "fake-user"
        g.scenariosSeed = scenarios
        g.personasSeed = personas
        g.scorecardSeed = [sessionID: scorecard]
        // Drive fetchSessionStatus straight to a scored state so the scoring
        // wait resolves and the scorecard renders in the offline loop.
        g.sessionStatusQueue = [.scored, .scored, .scored, .scored, .scored]
        // Seed Progress + History so those screens render rather than crash/empty.
        g.progressSeed = ProgressSummary(
            sessionsCompleted: 3,
            avgOverall: 81,
            perDimensionAvg: [
                "rapport": 84, "discovery": 78, "value": 86,
                "objection": 80, "close": 79, "control": 82,
            ],
            bestGrade: "B+",
            lastSessionAt: Date(timeIntervalSince1970: 1_747_440_000)
        )
        g.historySeed = [
            SessionSummary(id: sessionID,
                           scenarioID: "sample-discovery-warm",
                           personaID: "persona-sample-discovery-warm",
                           status: .scored,
                           durationSeconds: 372,
                           createdAt: Date(timeIntervalSince1970: 1_747_440_000)),
            SessionSummary(id: "sample-session-2",
                           scenarioID: "sample-objection-price",
                           personaID: "persona-sample-objection-price",
                           status: .scored,
                           durationSeconds: 511,
                           createdAt: Date(timeIntervalSince1970: 1_747_353_600)),
        ]
        return g
    }
}
