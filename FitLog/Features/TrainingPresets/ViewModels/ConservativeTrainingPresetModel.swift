//
//  ConservativeTrainingPresetModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class ConservativeTrainingPresetModel {
    private(set) var kind: ConservativeTrainingPresetKind
    private(set) var activatedAt: Date?

    private let store: any ConservativeTrainingPresetStoring

    init(store: any ConservativeTrainingPresetStoring = UserDefaultsConservativeTrainingPresetStore()) {
        self.store = store
        let envelope = store.loadEnvelope()
        self.kind = envelope.kind
        self.activatedAt = envelope.activatedAt
    }

    var isActive: Bool { kind.isActive }

    func select(_ next: ConservativeTrainingPresetKind, asOf now: Date = Date()) {
        kind = next
        activatedAt = next.isActive ? now : nil
        persist()
    }

    func turnOff() {
        select(.off)
    }

    func reload() {
        let envelope = store.loadEnvelope()
        kind = envelope.kind
        activatedAt = envelope.activatedAt
    }

    private func persist() {
        let envelope = ConservativeTrainingPresetEnvelopeV1(
            schemaVersion: ConservativeTrainingPresetEnvelopeV1.currentSchemaVersion,
            kind: kind,
            activatedAt: activatedAt
        )
        try? store.saveEnvelope(envelope)
    }
}
