//
//  SessionHistoryService.swift
//  FitLog
//
//  Completed-session history persistence. Callers own the in-memory session list
//  and any training-program reconciliation after a successful write.
//

import Foundation

@MainActor
final class SessionHistoryService {
    private let store: SessionStore
    private let failureReporter: PersistenceFailureReporter

    init(
        store: SessionStore,
        failureReporter: PersistenceFailureReporter
    ) {
        self.store = store
        self.failureReporter = failureReporter
    }

    func loadCompletedSessions() -> [WorkoutSession] {
        store.loadSessions()
    }

    func appendCompletedSession(_ session: WorkoutSession, into completedSessions: inout [WorkoutSession]) {
        var session = session
        if session.endTime != nil {
            session.clearRepeatPrefillTemplates()
        }
        if let existingIndex = completedSessions.firstIndex(where: { $0.id == session.id }) {
            completedSessions[existingIndex] = session
        } else {
            completedSessions.append(session)
        }
        if !store.upsertSession(session) {
            failureReporter.report("Could not save workout history. This session may be missing after you quit the app.")
        }
    }

    /// Template for a new live session from a **completed** session (library + flexible slots when possible).
    func workoutForNewSession(
        fromCompleted session: WorkoutSession,
        userWorkouts: [Workout],
        sessionInstance: (Workout) -> Workout
    ) -> Workout {
        if let library = userWorkouts.first(where: { $0.id == session.workout.id }) {
            return library.hasFlexibleSlots ? sessionInstance(library) : library
        }
        return session.workout
    }

    /// Most recent completed session today for this library workout (plan ref or legacy same workout id).
    func mostRecentCompletedSessionToday(
        forLibraryWorkoutId libraryWorkoutId: UUID,
        completedSessions: [WorkoutSession],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutSession? {
        let planRef = WorkoutPlanRef.workout(libraryWorkoutId)
        let candidates = completedSessions.filter { session in
            guard let end = session.endTime, calendar.isDate(end, inSameDayAs: referenceDate) else { return false }
            if session.sessionPlanOrigin == planRef { return true }
            if session.sessionPlanOrigin == nil, session.workout.id == libraryWorkoutId { return true }
            return false
        }
        return candidates.max(by: { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) })
    }

    /// Removes a completed session from history and persists. Returns false if save failed (state rolled back).
    @discardableResult
    func deleteCompletedSession(id: UUID, from completedSessions: inout [WorkoutSession]) -> Bool {
        let previous = completedSessions
        completedSessions.removeAll { $0.id == id }
        guard store.saveSessions(completedSessions) else {
            completedSessions = previous
            return false
        }
        return true
    }

    /// Re-inserts a session removed by `deleteCompletedSession` (e.g. Undo).
    @discardableResult
    func restoreCompletedSession(_ session: WorkoutSession, into completedSessions: inout [WorkoutSession]) -> Bool {
        guard !completedSessions.contains(where: { $0.id == session.id }) else { return true }
        var next = completedSessions
        next.append(session)
        next.sort { ($0.endTime ?? .distantPast) > ($1.endTime ?? .distantPast) }
        let previous = completedSessions
        completedSessions = next
        guard store.saveSessions(completedSessions) else {
            completedSessions = previous
            return false
        }
        return true
    }

    @discardableResult
    func saveSessions(_ completedSessions: [WorkoutSession]) -> Bool {
        let ok = store.saveSessions(completedSessions)
        if !ok {
            failureReporter.report("Could not save workout history.")
        }
        return ok
    }
}
