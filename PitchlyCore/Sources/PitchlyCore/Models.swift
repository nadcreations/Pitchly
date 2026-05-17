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
    private enum CodingKeys: String, CodingKey {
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
    private enum CodingKeys: String, CodingKey {
        case id, name, difficulty
        case scenarioID = "scenario_id"
        case voiceID = "voice_id"
        case systemPrompt = "system_prompt"
    }
}

public struct ScoreDimension: Codable, Sendable, Equatable, Identifiable {
    /// `id == key`. The backend rubric guarantees the 6 dimension keys are
    /// unique within a scorecard, so this is a safe stable identity.
    public var id: String { key }
    public let key: String
    public let label: String
    public let score: Int
    public let weight: Double
    public let evidenceQuote: String
    public let tsMs: Int
    private enum CodingKeys: String, CodingKey {
        case key, label, score, weight
        case evidenceQuote = "evidence_quote"
        case tsMs = "ts_ms"
    }
}

/// Not `Identifiable`: the backend does not guarantee `ts_ms` is unique within
/// a scorecard, so there is no safe stable id. Views iterate by index.
public struct BetterLine: Codable, Sendable, Equatable {
    public let tsMs: Int
    public let youSaid: String
    public let suggested: String
    public let why: String
    private enum CodingKeys: String, CodingKey {
        case tsMs = "ts_ms"
        case youSaid = "you_said"
        case suggested, why
    }
}

public struct Scorecard: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let sessionID: String
    public let overall: Int
    /// Backend rubric emits exactly "A"/"B"/"C"/"D"/"F". Kept as `String`
    /// (not an enum) so an unexpected value degrades gracefully in the UI
    /// rather than failing the entire scorecard decode.
    public let letter: String
    public let dimensions: [ScoreDimension]
    public let strengths: [String]
    public let gaps: [String]
    public let betterLines: [BetterLine]
    public let summary: String
    public let rubricVersion: String
    public let modelVersion: String
    public let createdAt: Date
    private enum CodingKeys: String, CodingKey {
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
    private enum CodingKeys: String, CodingKey {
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
    private enum CodingKeys: String, CodingKey {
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
    public init(
        id: String,
        displayName: String? = nil,
        role: RoleType = .closer,
        typicalDealValue: Double? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.role = role
        self.typicalDealValue = typicalDealValue
    }
    private enum CodingKeys: String, CodingKey {
        case id, role
        case displayName = "display_name"
        case typicalDealValue = "typical_deal_value"
    }
}

public struct StartSessionResponse: Codable, Sendable, Equatable {
    public let sessionId: String
    public let clientToken: String
}
