//
//  TrialPeriodMemoryStore.swift
//  FitLog
//
//  Remembers observed trials locally so a later `.normal` renewal can be
//  recognized as a conversion. Records are keyed by a purchase fingerprint
//  (product + original purchase stamp), never by App User ID.
//

import Foundation

struct TrialPeriodMemorySnapshot: Codable, Equatable, Sendable {
    var fingerprint: String
    var wasInTrial: Bool
    var productToken: String
    var expirationStamp: String?
}

@MainActor
final class TrialPeriodMemoryStore {
    static let storageKey = "fitlog.entitlement.trialPeriod.v2"
    static let legacyStorageKey = "fitlog.entitlement.trialPeriod.v1"
    static let shared = TrialPeriodMemoryStore()

    private let defaults: UserDefaults
    private let recordLimit: Int

    init(defaults: UserDefaults = .standard, recordLimit: Int = 8) {
        self.defaults = defaults
        self.recordLimit = max(1, recordLimit)
        defaults.removeObject(forKey: Self.legacyStorageKey)
    }

    /// Latest snapshot, if any. Prefer `snapshot(for:)` when a fingerprint is known.
    var snapshot: TrialPeriodMemorySnapshot? {
        load().records.last
    }

    func snapshot(for fingerprint: String) -> TrialPeriodMemorySnapshot? {
        load().records.first { $0.fingerprint == fingerprint }
    }

    /// Records the latest entitlement period for this purchase fingerprint.
    /// Inactive access updates only the matching fingerprint so another
    /// account's trial record is not clobbered.
    func record(
        fingerprint: String?,
        isActive: Bool,
        isInTrialPeriod: Bool,
        isPromotional: Bool,
        productID: String?,
        expirationDate: Date?
    ) {
        guard let fingerprint, !fingerprint.isEmpty else { return }
        var state = load()

        if !isActive || isPromotional {
            if let index = state.records.firstIndex(where: { $0.fingerprint == fingerprint }) {
                state.records[index].wasInTrial = false
                save(state)
            }
            return
        }

        let token = TrialStartDetector.productToken(productID ?? "")
        let stamp = expirationDate.map(TrialRecapDedupeKey.utcStamp)
        let next = TrialPeriodMemorySnapshot(
            fingerprint: fingerprint,
            wasInTrial: isInTrialPeriod,
            productToken: token,
            expirationStamp: stamp
        )
        if let index = state.records.firstIndex(where: { $0.fingerprint == fingerprint }) {
            state.records[index] = next
        } else {
            state.records.append(next)
        }
        let overflow = state.records.count - recordLimit
        if overflow > 0 {
            state.records.removeFirst(overflow)
        }
        save(state)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: legacyStorageKey)
    }

    private func load() -> State {
        guard let data = defaults.data(forKey: Self.storageKey) else { return State() }
        return (try? JSONDecoder().decode(State.self, from: data)) ?? State()
    }

    private func save(_ state: State) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private struct State: Codable, Equatable {
        var records: [TrialPeriodMemorySnapshot] = []
    }
}
