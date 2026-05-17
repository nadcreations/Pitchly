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
