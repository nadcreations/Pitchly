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
