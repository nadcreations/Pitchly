import Foundation

public enum APIError: Error, Equatable {
    case unauthorized
    case server(Int)
    case decoding
    case transport
}
