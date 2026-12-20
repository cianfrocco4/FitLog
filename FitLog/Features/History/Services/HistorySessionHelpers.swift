//
//  HistorySessionHelpers.swift
//  FitLog
//

import SwiftUI

func completedSessionIsSameCalendarDay(
    _ session: WorkoutSession,
    as reference: Date = Date(),
    calendar: Calendar = .current
) -> Bool {
    guard let end = session.endTime else { return false }
    return calendar.isDate(end, inSameDayAs: reference)
}

@MainActor
func startAgainFromCompletedSession(
    _ session: WorkoutSession,
    currentVM: CurrentWorkoutSessionViewModel,
    openCurrentWorkoutSheet: (() -> Void)?,
    setPendingReplace: @escaping (PendingWorkoutReplace?) -> Void
) {
    currentVM.startWorkoutResumingFromCompleted(session) {
        setPendingReplace($0)
    }
    if currentVM.isInProgress {
        openCurrentWorkoutSheet?()
    }
}

/// Starts a new session today from a completed one. Last sets are prefilled and unlogged.
/// An in-progress workout uses the same replace confirmation as starting any other workout.
@MainActor
func repeatWorkoutFromCompletedSession(
    _ session: WorkoutSession,
    currentVM: CurrentWorkoutSessionViewModel,
    openCurrentWorkoutSheet: (() -> Void)?,
    dismissCurrentWorkoutSheet: (() -> Void)? = nil,
    setPendingReplace: @escaping (PendingWorkoutReplace?) -> Void,
    now: Date = Date()
) {
    var needsReplaceConfirmation = false
    currentVM.startWorkoutRepeatingFromCompleted(session, now: now) {
        needsReplaceConfirmation = true
        setPendingReplace($0)
    }
    if needsReplaceConfirmation {
        // The confirmation lives on the tab shell. An open workout sheet would cover it.
        dismissCurrentWorkoutSheet?()
        return
    }
    if currentVM.isInProgress {
        openCurrentWorkoutSheet?()
    }
}

enum RepeatWorkoutLookup {
    /// Most recent completed session whose `endTime` falls on `day`. Incomplete sessions are skipped.
    static func mostRecentCompletedSession(
        onDay day: Date,
        in sessions: [WorkoutSession],
        calendar: Calendar = .current
    ) -> WorkoutSession? {
        let matches = sessions.filter { session in
            guard let end = session.endTime else { return false }
            return calendar.isDate(end, inSameDayAs: day)
        }
        return matches.max { lhs, rhs in
            let leftEnd = lhs.endTime ?? lhs.startTime
            let rightEnd = rhs.endTime ?? rhs.startTime
            if leftEnd != rightEnd { return leftEnd < rightEnd }
            return lhs.startTime < rhs.startTime
        }
    }

    /// Completed session to offer as “Repeat yesterday” from History and the quick-log deep link.
    /// Returns nil when yesterday has no completed session.
    static func mostRecentCompletedSessionYesterday(
        in sessions: [WorkoutSession],
        reference: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutSession? {
        let startOfToday = calendar.startOfDay(for: reference)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) else {
            return nil
        }
        return mostRecentCompletedSession(onDay: yesterday, in: sessions, calendar: calendar)
    }
}

@MainActor
func fitlogDeleteCompletedSessionWithUndo(
    _ session: WorkoutSession,
    dataVM: DataManager,
    undoManager: UndoManager?
) {
    let snapshot = session
    guard dataVM.deleteCompletedSession(id: session.id) else { return }
    guard let um = undoManager else { return }
    let dm = dataVM
    um.registerUndo(withTarget: um) { _ in
        _ = dm.restoreCompletedSession(snapshot)
    }
    um.setActionName("Delete Workout")
}

func historySessionPRBadgeLabel(_ kind: PersonalRecordEvent.Kind) -> String {
    switch kind {
    case .maxWeight: return "Wt PR"
    case .estimatedOneRM: return "1RM PR"
    case .maxVolumeSet: return "Vol PR"
    case .maxDistance: return "Dist PR"
    case .bestPace: return "Pace PR"
    case .longestDuration: return "Time PR"
    case .maxCalories: return "Cal PR"
    }
}
