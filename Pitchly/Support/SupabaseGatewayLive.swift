import Foundation
import PitchlyCore
import Supabase

final class SupabaseGatewayLive: SupabaseGateway, @unchecked Sendable {
    private let client: SupabaseClient

    init(config: PitchlyConfig) {
        client = SupabaseClient(supabaseURL: config.supabaseURL, supabaseKey: config.supabaseAnonKey)
    }

    var currentUserID: String? { client.auth.currentUser?.id.uuidString.lowercased() }

    func signInAnonymously() async throws {
        _ = try await client.auth.signInAnonymously()
    }

    func signInWithApple(idToken: String, nonce: String) async throws {
        _ = try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce))
    }

    func signOut() async throws { try await client.auth.signOut() }

    func currentAccessToken() async throws -> String {
        try await client.auth.session.accessToken
    }

    func fetchScenarios() async throws -> [Scenario] {
        try await client.from("scenarios")
            .select()
            .eq("is_active", value: true)
            .order("sort_order")
            .execute()
            .value
    }

    func fetchPersonas(scenarioID: String) async throws -> [Persona] {
        try await client.from("personas")
            .select()
            .eq("scenario_id", value: scenarioID)
            .execute()
            .value
    }

    func fetchHistory() async throws -> [SessionSummary] {
        try await client.from("sessions")
            .select("id,scenario_id,persona_id,status,duration_seconds,created_at")
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    func fetchScorecard(sessionID: String) async throws -> Scorecard? {
        let rows: [Scorecard] = try await client.from("scorecards")
            .select()
            .eq("session_id", value: sessionID)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    func fetchProgress() async throws -> ProgressSummary? {
        let rows: [ProgressSummary] = try await client.from("progress_summaries")
            .select()
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    func loadProfile() async throws -> Profile? {
        guard let uid = currentUserID else { return nil }
        let rows: [Profile] = try await client.from("profiles")
            .select()
            .eq("id", value: uid)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    func saveProfile(_ profile: Profile) async throws {
        try await client.from("profiles").upsert(profile).execute()
    }

    func fetchSessionStatus(_ sessionID: String) async throws -> SessionStatus {
        struct Row: Decodable { let status: SessionStatus }
        let row: Row = try await client.from("sessions")
            .select("status").eq("id", value: sessionID).single().execute().value
        return row.status
    }
}
