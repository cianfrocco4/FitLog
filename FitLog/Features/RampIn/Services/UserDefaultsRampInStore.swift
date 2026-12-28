//
//  UserDefaultsRampInStore.swift
//  FitLog
//
//  Local JSON store for standalone Ramp-in. Corrupt payloads return Off
//  and never crash.
//

import Foundation
import os

private let rampInStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "RampIn"
)

protocol RampInStoring: Sendable {
    func loadEnvelope() -> RampInEnvelopeV1
    func saveEnvelope(_ envelope: RampInEnvelopeV1) throws
    func clear()
}

enum RampInStoreError: Error, Equatable {
    case encodingFailed
}

final class UserDefaultsRampInStore: RampInStoring, @unchecked Sendable {
    static let storageKey = "fitlog.rampIn.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    func loadEnvelope() -> RampInEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            return try decoder.decode(RampInEnvelopeV1.self, from: data)
        } catch {
            rampInStoreLog.error("Ramp-in payload unreadable; returning Off")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: RampInEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = RampInEnvelopeV1.currentSchemaVersion
        if !payload.isEnabled {
            payload.startedAt = nil
        }
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            rampInStoreLog.error("Ramp-in payload could not be encoded")
            throw RampInStoreError.encodingFailed
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}

final class InMemoryRampInStore: RampInStoring, @unchecked Sendable {
    private var envelope: RampInEnvelopeV1

    init(envelope: RampInEnvelopeV1 = .empty) {
        self.envelope = envelope
    }

    func loadEnvelope() -> RampInEnvelopeV1 {
        envelope
    }

    func saveEnvelope(_ envelope: RampInEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = RampInEnvelopeV1.currentSchemaVersion
        if !payload.isEnabled {
            payload.startedAt = nil
        }
        self.envelope = payload
    }

    func clear() {
        envelope = .empty
    }
}

enum RampInRuntime {
    static func currentEnvelope(
        store: any RampInStoring = UserDefaultsRampInStore()
    ) -> RampInEnvelopeV1 {
        store.loadEnvelope()
    }

    static func isActive(
        store: any RampInStoring = UserDefaultsRampInStore()
    ) -> Bool {
        store.loadEnvelope().isActive
    }

    @MainActor
    static func recordCompletedSession(
        _ session: WorkoutSession,
        store: any RampInStoring = UserDefaultsRampInStore()
    ) {
        let model = RampInModel(store: store)
        model.recordCompletedSession(session)
    }

    static func applyWorkoutOverlay(
        to workout: inout Workout,
        library: [Exercise] = [],
        store: any RampInStoring = UserDefaultsRampInStore()
    ) {
        let envelope = store.loadEnvelope()
        guard envelope.isActive else { return }
        RampInProgramOverlay.apply(to: &workout, envelope: envelope, library: library)
    }

    static func applyRepeatSessionOverlay(
        to session: inout WorkoutSession,
        programmedWorkout: Workout? = nil,
        library: [Exercise] = [],
        store: any RampInStoring = UserDefaultsRampInStore()
    ) {
        let envelope = store.loadEnvelope()
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &session,
            programmedWorkout: programmedWorkout,
            envelope: envelope,
            library: library
        )
    }
}
