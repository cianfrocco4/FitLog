//
//  InjuryLimitationStore.swift
//  FitLog
//
//  Protocol-backed CRUD for the persistent injury & limitation profile.
//

import Foundation

enum InjuryLimitationStoreError: Error, Equatable {
    case encodingFailed
    case notFound
}

protocol InjuryLimitationStore: Sendable {
    func loadAll() -> [InjuryLimitation]
    func loadActive() -> [InjuryLimitation]
    func reload() -> [InjuryLimitation]
    func upsert(_ limitation: InjuryLimitation) throws
    func delete(id: UUID) throws
    func setActive(id: UUID, isActive: Bool) throws
    func replaceAll(_ limitations: [InjuryLimitation]) throws
}
