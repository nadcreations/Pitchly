import Foundation

public struct PitchlyConfig: Sendable {
    public let supabaseURL: URL
    public let supabaseAnonKey: String
    public let functionsBaseURL: URL

    public enum ConfigError: Error, Equatable {
        case missing(String)
        case invalidURL(String)
    }

    public init(dict: [String: String]) throws {
        func req(_ k: String) throws -> String {
            guard let v = dict[k], !v.isEmpty else { throw ConfigError.missing(k) }
            return v
        }
        func url(_ k: String) throws -> URL {
            let s = try req(k)
            // Defensive guard against a malformed Info.plist value; not expected
            // to trigger for well-formed Supabase/Functions URLs.
            guard let u = URL(string: s) else { throw ConfigError.invalidURL(k) }
            return u
        }
        self.supabaseURL = try url("SUPABASE_URL")
        self.supabaseAnonKey = try req("SUPABASE_ANON_KEY")
        self.functionsBaseURL = try url("FUNCTIONS_BASE_URL")
    }
}
