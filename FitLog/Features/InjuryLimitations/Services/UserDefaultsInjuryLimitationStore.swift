//
//  UserDefaultsInjuryLimitationStore.swift
//  FitLog
//
//  Local-first Codable JSON store. Reads and writes the existing training-
//  limitations envelope so backup/restore and Schema V6 stay unchanged.
//

import Foundation
import os

private let injuryLimitationStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "InjuryLimitations"
)

final class UserDefaultsInjuryLimitationStore: InjuryLimitationStore, @unchecked Sendable {
    static let storageKey = UserDefaultsLimitationStore.storageKey

    private let backing: UserDefaultsLimitationStore

    init(defaults: UserDefaults = .standard) {
        self.backing = UserDefaultsLimitationStore(defaults: defaults)
    }

    func loadAll() -> [InjuryLimitation] {
        backing.loadEnvelope().limitations.map(InjuryLimitation.init)
    }

    func loadActive() -> [InjuryLimitation] {
        loadAll().filter(\.isActive)
    }

    func reload() -> [InjuryLimitation] {
        loadAll()
    }

    func upsert(_ limitation: InjuryLimitation) throws {
        var envelope = backing.loadEnvelope()
        let cleaned = InjuryLimitation(
            id: limitation.id,
            region: limitation.region,
            severity: limitation.severity,
            note: limitation.note,
            isActive: limitation.isActive,
            isResolved: limitation.isResolved,
            updatedAt: limitation.updatedAt
        )
        if let index = envelope.limitations.firstIndex(where: { $0.id == cleaned.id }) {
            envelope.limitations[index] = cleaned.asTrainingLimitation(merging: envelope.limitations[index])
        } else {
            envelope.limitations.append(cleaned.asTrainingLimitation())
        }
        try save(envelope)
    }

    func delete(id: UUID) throws {
        var envelope = backing.loadEnvelope()
        let before = envelope.limitations.count
        envelope.limitations.removeAll { $0.id == id }
        guard envelope.limitations.count != before else {
            throw InjuryLimitationStoreError.notFound
        }
        try save(envelope)
    }

    func setActive(id: UUID, isActive: Bool) throws {
        var envelope = backing.loadEnvelope()
        guard let index = envelope.limitations.firstIndex(where: { $0.id == id }) else {
            throw InjuryLimitationStoreError.notFound
        }
        if isActive {
            envelope.limitations[index].status = .active
            envelope.limitations[index].resolvedAt = nil
        } else if envelope.limitations[index].status != .resolved {
            envelope.limitations[index].status = .paused
            envelope.limitations[index].resolvedAt = nil
        }
        envelope.limitations[index].updatedAt = Date()
        try save(envelope)
    }

    func replaceAll(_ limitations: [InjuryLimitation]) throws {
        var envelope = backing.loadEnvelope()
        let existingByID = Dictionary(uniqueKeysWithValues: envelope.limitations.map { ($0.id, $0) })
        envelope.limitations = limitations.map { item in
            item.asTrainingLimitation(merging: existingByID[item.id])
        }
        try save(envelope)
    }

    private func save(_ envelope: TrainingLimitationEnvelopeV1) throws {
        do {
            try backing.saveEnvelope(envelope)
        } catch {
            injuryLimitationStoreLog.error("Injury limitation payload could not be encoded")
            throw InjuryLimitationStoreError.encodingFailed
        }
    }
}

final class InMemoryInjuryLimitationStore: InjuryLimitationStore, @unchecked Sendable {
    private var items: [InjuryLimitation]

    init(items: [InjuryLimitation] = []) {
        self.items = items
    }

    func loadAll() -> [InjuryLimitation] { items }

    func loadActive() -> [InjuryLimitation] { items.filter(\.isActive) }

    func reload() -> [InjuryLimitation] { items }

    func upsert(_ limitation: InjuryLimitation) throws {
        if let index = items.firstIndex(where: { $0.id == limitation.id }) {
            items[index] = limitation
        } else {
            items.append(limitation)
        }
    }

    func delete(id: UUID) throws {
        let before = items.count
        items.removeAll { $0.id == id }
        guard items.count != before else {
            throw InjuryLimitationStoreError.notFound
        }
    }

    func setActive(id: UUID, isActive: Bool) throws {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            throw InjuryLimitationStoreError.notFound
        }
        items[index].isActive = isActive
        items[index].updatedAt = Date()
    }

    func replaceAll(_ limitations: [InjuryLimitation]) throws {
        items = limitations
    }
}
