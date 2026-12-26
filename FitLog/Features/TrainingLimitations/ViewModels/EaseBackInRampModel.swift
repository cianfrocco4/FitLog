//
//  EaseBackInRampModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class EaseBackInRampModel {
    private(set) var pendingOffer: EaseBackInOffer?
    private(set) var ramps: [EaseBackInRamp]

    private let store: any EaseBackInRampStoring

    init(store: any EaseBackInRampStoring = UserDefaultsEaseBackInRampStore()) {
        self.store = store
        let envelope = store.loadEnvelope()
        self.pendingOffer = envelope.pendingOffer
        self.ramps = envelope.ramps
    }

    var activeRamps: [EaseBackInRamp] {
        ramps.filter(\.isActive)
    }

    var primaryActiveRamp: EaseBackInRamp? {
        activeRamps.first
    }

    /// Queue an optional offer after a limitation is marked resolved. Never starts the ramp.
    func offerAfterResolving(_ limitation: TrainingLimitation, asOf now: Date = Date()) {
        if activeRamps.contains(where: { $0.snapshot.limitationID == limitation.id }) {
            return
        }
        pendingOffer = EaseBackInOffer(
            snapshot: EaseBackInLimitationSnapshot(limitation: limitation),
            offeredAt: now
        )
        persist()
    }

    func startPendingOffer(sessionCount: Int = EaseBackInRamp.defaultSessionCount, asOf now: Date = Date()) {
        guard let offer = pendingOffer else { return }
        let ramp = EaseBackInRamp(
            snapshot: offer.snapshot,
            plannedSessions: sessionCount,
            startedAt: now
        )
        ramps.removeAll { $0.snapshot.limitationID == offer.snapshot.limitationID }
        ramps.append(ramp)
        pendingOffer = nil
        persist()
    }

    func declinePendingOffer() {
        pendingOffer = nil
        persist()
    }

    func dismissRamp(id: UUID, asOf now: Date = Date()) {
        guard let index = ramps.firstIndex(where: { $0.id == id }) else { return }
        ramps[index].remainingSessions = 0
        ramps[index].endedAt = now
        persist()
    }

    func dismissAllActiveRamps(asOf now: Date = Date()) {
        for index in ramps.indices where ramps[index].isActive {
            ramps[index].remainingSessions = 0
            ramps[index].endedAt = now
        }
        persist()
    }

    /// Decrements each active ramp once per completed session that touches a previously flagged exercise.
    func recordCompletedSession(
        _ session: WorkoutSession,
        library: [Exercise],
        displayName: (Exercise) -> String = { $0.name },
        asOf now: Date = Date()
    ) {
        guard session.isCompleted else { return }
        var changed = false
        for index in ramps.indices where ramps[index].isActive {
            if ramps[index].countedSessionIDs.contains(session.id) { continue }
            guard EaseBackInRampMatcher.sessionTouchesRamp(
                session,
                ramp: ramps[index],
                library: library,
                displayName: displayName
            ) else { continue }
            ramps[index].countedSessionIDs.append(session.id)
            ramps[index].remainingSessions = max(0, ramps[index].remainingSessions - 1)
            if ramps[index].remainingSessions == 0 {
                ramps[index].endedAt = now
            }
            changed = true
        }
        if changed {
            persist()
        }
    }

    func matchingRamp(
        exercise: Exercise,
        displayName: String? = nil,
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> EaseBackInRamp? {
        EaseBackInRampMatcher.matchingRamp(
            exercise: exercise,
            displayName: displayName,
            ramps: activeRamps,
            loggedSide: loggedSide,
            isUnilateral: isUnilateral
        )
    }

    func reload() {
        let envelope = store.loadEnvelope()
        pendingOffer = envelope.pendingOffer
        ramps = envelope.ramps
    }

    func clear() {
        pendingOffer = nil
        ramps = []
        store.clear()
    }

    private func persist() {
        let envelope = EaseBackInRampEnvelopeV1(
            schemaVersion: EaseBackInRampEnvelopeV1.currentSchemaVersion,
            pendingOffer: pendingOffer,
            ramps: ramps
        )
        try? store.saveEnvelope(envelope)
    }
}

/// Runtime helper so session completion can decrement ramps from local storage.
enum EaseBackInRampRuntime {
    @MainActor
    static func recordCompletedSession(
        _ session: WorkoutSession,
        library: [Exercise],
        store: any EaseBackInRampStoring = UserDefaultsEaseBackInRampStore()
    ) {
        let model = EaseBackInRampModel(store: store)
        model.recordCompletedSession(session, library: library)
    }
}
