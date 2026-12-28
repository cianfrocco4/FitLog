//
//  RampInModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class RampInModel {
    private(set) var envelope: RampInEnvelopeV1

    private let store: any RampInStoring

    init(store: any RampInStoring = UserDefaultsRampInStore()) {
        self.store = store
        self.envelope = store.loadEnvelope()
    }

    var isActive: Bool { envelope.isActive }
    var isEnabled: Bool { envelope.isEnabled }
    var sessionCount: RampInSessionCount { envelope.sessionCount }
    var completedSessions: Int { envelope.completedSessions }
    var remainingSessions: Int { envelope.remainingSessions }

    var progressLine: String {
        RampInCopy.progressLine(
            completedSessions: envelope.completedSessions,
            plannedSessions: envelope.sessionCount.rawValue
        )
    }

    func turnOn(
        sessionCount: RampInSessionCount = .default,
        asOf now: Date = Date()
    ) {
        envelope.isEnabled = true
        envelope.sessionCount = sessionCount
        envelope.completedSessions = 0
        envelope.countedSessionIDs = []
        envelope.startedAt = now
        envelope.completedAt = nil
        persist()
    }

    func setSessionCount(_ count: RampInSessionCount) {
        guard envelope.isEnabled else {
            envelope.sessionCount = count
            persist()
            return
        }
        envelope.sessionCount = count
        if envelope.completedSessions >= count.rawValue {
            envelope.completedSessions = count.rawValue
            envelope.isEnabled = false
            envelope.completedAt = envelope.completedAt ?? Date()
        }
        persist()
    }

    func turnOff() {
        envelope.isEnabled = false
        envelope.completedAt = envelope.completedAt ?? Date()
        persist()
    }

    func dismissInactivityOffer(lastSessionDate: Date, calendar: Calendar = .current) {
        envelope.dismissedInactivityGapKey = RampInInactivityOffer.gapKey(
            lastSessionDate: lastSessionDate,
            calendar: calendar
        )
        persist()
    }

    func shouldShowInactivityOffer(
        lastSessionDate: Date?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        RampInInactivityOffer.shouldOffer(
            lastSessionDate: lastSessionDate,
            now: now,
            isRampActive: envelope.isActive,
            dismissedGapKey: envelope.dismissedInactivityGapKey,
            calendar: calendar
        )
    }

    /// Counts a qualifying completed workout once per session ID.
    func recordCompletedSession(_ session: WorkoutSession, asOf now: Date = Date()) {
        guard session.isCompleted else { return }
        guard sessionHasLoggedTraining(session) else { return }
        guard envelope.isActive else { return }
        if envelope.countedSessionIDs.contains(session.id) { return }
        envelope.countedSessionIDs.append(session.id)
        envelope.completedSessions = min(
            envelope.sessionCount.rawValue,
            envelope.completedSessions + 1
        )
        if envelope.completedSessions >= envelope.sessionCount.rawValue {
            envelope.isEnabled = false
            envelope.completedAt = now
        }
        persist()
    }

    func reload() {
        envelope = store.loadEnvelope()
    }

    func clear() {
        envelope = .empty
        store.clear()
    }

    private func persist() {
        envelope.schemaVersion = RampInEnvelopeV1.currentSchemaVersion
        try? store.saveEnvelope(envelope)
    }

    /// Empty finishes, warmup-only logs, and accidental starts are not Ramp-in sessions.
    private func sessionHasLoggedTraining(_ session: WorkoutSession) -> Bool {
        session.exerciseLogs.contains { log in
            log.loggedSets.contains { set in
                set.countsTowardRecommendedSets || set.countsTowardCardioTotals
            }
        }
    }
}
