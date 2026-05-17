import Testing
import Foundation
@testable import PitchlyCore

private struct StubTransport: HTTPTransport {
    let handler: @Sendable (URLRequest) -> (Data, Int)
    func send(_ request: URLRequest) async throws -> (Data, Int) { handler(request) }
}
private final class Box<T>: @unchecked Sendable { var value: T? }
private let base = URL(string: "https://x.functions.supabase.co")!

@Test func startSessionSuccess() async throws {
    let box = Box<URLRequest>()
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { req in
        box.value = req
        return (Data(#"{"sessionId":"s9","clientToken":"tok"}"#.utf8), 200)
    })
    let r = try await api.startSession(personaID: "p1", accessToken: "jwt")
    #expect(r.sessionId == "s9")
    #expect(r.clientToken == "tok")
    #expect(box.value?.url?.absoluteString == "https://x.functions.supabase.co/start-session")
    #expect(box.value?.value(forHTTPHeaderField: "Authorization") == "Bearer jwt")
}

@Test func startSessionUnauthorized() async {
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { _ in (Data("no".utf8), 401) })
    await #expect(throws: APIError.unauthorized) {
        _ = try await api.startSession(personaID: "p1", accessToken: "bad")
    }
}

@Test func startSessionServerError() async {
    let api = StartSessionAPI(baseURL: base, transport: StubTransport { _ in (Data("boom".utf8), 500) })
    await #expect(throws: APIError.server(500)) {
        _ = try await api.startSession(personaID: "p1", accessToken: "jwt")
    }
}
