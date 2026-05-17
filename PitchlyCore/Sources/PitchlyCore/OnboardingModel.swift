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
