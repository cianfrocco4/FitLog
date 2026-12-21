//
//  TrialPeriodMemoryStore.swift
//  FitLog
//
//  Remembers the last observed trial locally so a later `.normal` renewal can
//  be recognized as a conversion. Catalog product tokens and timestamps only.
//

import Foundation

struct TrialPeriodMemorySnapshot: Codable, Equatable, Sendable {
    var wasInTrial: Bool
    var productToken: String
    var expirationStamp: String?
}

@MainActor
final class TrialPeriodMemoryStore {
    static let storageKey = "fitlog.entitlement.trialPeriod.v1"
    static let shared = TrialPeriodMemoryStore()

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var snapshot: TrialPeriodMemorySnapshot? {
        guard let data = defaults.data(forKey: Self.storageKey) else { return nil }
        return try? JSONDecoder().decode(TrialPeriodMemorySnapshot.self, from: data)
    }

    /// Records the latest entitlement period. Inactive or promotional access
    /// clears trial memory so a later paid purchase is not counted as conversion.
    func record(
        isActive: Bool,
        isInTrialPeriod: Bool,
        isPromotional: Bool,
        productID: String?,
        expirationDate: Date?
    ) {
        guard isActive, !isPromotional else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        if isInTrialPeriod {
            let token = TrialStartDetector.productToken(productID ?? "")
            let stamp = expirationDate.map(TrialRecapDedupeKey.utcStamp)
            let snapshot = TrialPeriodMemorySnapshot(
                wasInTrial: true,
                productToken: token,
                expirationStamp: stamp
            )
            save(snapshot)
            return
        }
        if var current = snapshot, current.wasInTrial {
            current.wasInTrial = false
            save(current)
        }
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    private func save(_ snapshot: TrialPeriodMemorySnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
