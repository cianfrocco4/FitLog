//
//  TrainingLimitationsModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable @MainActor
final class TrainingLimitationsModel {
    private(set) var limitations: [TrainingLimitation]
    private(set) var legacyNotesPromptDismissed: Bool

    private let store: any LimitationStoring

    init(store: any LimitationStoring = UserDefaultsLimitationStore()) {
        self.store = store
        let envelope = store.loadEnvelope()
        self.limitations = envelope.limitations
        self.legacyNotesPromptDismissed = envelope.legacyNotesPromptDismissed
    }

    var active: [TrainingLimitation] {
        limitations.filter { $0.status == .active }
    }

    var paused: [TrainingLimitation] {
        limitations.filter { $0.status == .paused }
    }

    var resolved: [TrainingLimitation] {
        limitations.filter { $0.status == .resolved }
    }

    var nonResolvedCount: Int {
        limitations.filter(\.isNonResolved).count
    }

    func dueForReview(asOf now: Date = Date(), calendar: Calendar = .current) -> [TrainingLimitation] {
        let startOfToday = calendar.startOfDay(for: now)
        return limitations.filter { limitation in
            guard limitation.status == .active, let reviewDate = limitation.reviewDate else {
                return false
            }
            let reviewDay = calendar.startOfDay(for: reviewDate)
            guard reviewDay <= startOfToday else { return false }
            if let snoozed = limitation.reviewSnoozedUntil {
                return calendar.startOfDay(for: snoozed) <= startOfToday
            }
            return true
        }
    }

    func upsert(_ limitation: TrainingLimitation) {
        var next = limitation
        next.movementPatterns = TrainingLimitation.normalizedPatterns(next.movementPatterns)
        next.excludedExerciseIDs = TrainingLimitation.normalizedIDs(
            next.excludedExerciseIDs,
            cap: TrainingLimitation.maxExplicitExercises
        )
        next.excludedExerciseNames = TrainingLimitation.normalizedNames(
            next.excludedExerciseNames,
            cap: TrainingLimitation.maxExplicitExercises
        )
        next.note = LimitationNoteSanitizer.clean(next.note)
        next.updatedAt = Date()

        if let index = limitations.firstIndex(where: { $0.id == next.id }) {
            let previous = limitations[index]
            if previous.status == .resolved, next.status != .resolved,
               nonResolvedCount >= TrainingLimitation.maxNonResolved {
                return
            }
            limitations[index] = next
        } else {
            if next.status != .resolved, nonResolvedCount >= TrainingLimitation.maxNonResolved {
                return
            }
            if next.createdAt.timeIntervalSince1970 == 0 {
                next.createdAt = Date()
            }
            limitations.append(next)
        }
        persist()
    }

    func pause(id: UUID) {
        update(id: id) { limitation in
            limitation.status = .paused
            limitation.resolvedAt = nil
        }
    }

    func resume(id: UUID) {
        guard let current = limitations.first(where: { $0.id == id }) else { return }
        if current.status == .resolved, nonResolvedCount >= TrainingLimitation.maxNonResolved {
            return
        }
        update(id: id) { limitation in
            limitation.status = .active
            limitation.resolvedAt = nil
        }
    }

    func resolve(id: UUID, asOf now: Date = Date()) {
        update(id: id) { limitation in
            limitation.status = .resolved
            limitation.resolvedAt = now
        }
    }

    func delete(id: UUID) {
        limitations.removeAll { $0.id == id }
        persist()
    }

    func snoozeReview(id: UUID, days: Int, asOf now: Date = Date(), calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        let until = calendar.date(byAdding: .day, value: days, to: start) ?? start
        update(id: id) { limitation in
            limitation.reviewSnoozedUntil = until
        }
    }

    func keepAndReschedule(
        id: UUID,
        weeks: Int,
        asOf now: Date = Date(),
        calendar: Calendar = .current
    ) {
        let start = calendar.startOfDay(for: now)
        let next = calendar.date(byAdding: .day, value: weeks * 7, to: start) ?? start
        update(id: id) { limitation in
            limitation.status = .active
            limitation.reviewDate = next
            limitation.reviewSnoozedUntil = nil
            limitation.resolvedAt = nil
        }
    }

    func dismissLegacyNotesPrompt() {
        legacyNotesPromptDismissed = true
        persist()
    }

    func reload() {
        let envelope = store.loadEnvelope()
        limitations = envelope.limitations
        legacyNotesPromptDismissed = envelope.legacyNotesPromptDismissed
    }

    func canAddNonResolvedLimitation() -> Bool {
        nonResolvedCount < TrainingLimitation.maxNonResolved
    }

    private func update(id: UUID, mutate: (inout TrainingLimitation) -> Void) {
        guard let index = limitations.firstIndex(where: { $0.id == id }) else { return }
        mutate(&limitations[index])
        limitations[index].updatedAt = Date()
        persist()
    }

    private func persist() {
        let envelope = TrainingLimitationEnvelopeV1(
            schemaVersion: TrainingLimitationEnvelopeV1.currentSchemaVersion,
            limitations: limitations,
            legacyNotesPromptDismissed: legacyNotesPromptDismissed
        )
        try? store.saveEnvelope(envelope)
    }
}
