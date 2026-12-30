//
//  ActiveWorkoutAutoAdvancePlanner.swift
//  FitLog
//
//  Pure decisions for per-exercise auto-done when recommended working sets are logged.
//

import Foundation

enum ActiveWorkoutAutoAdvanceEffect: Equatable, Sendable {
    case none
    case clearPending(UUID)
    case armPendingUntilRestEnds(logId: UUID)
    case finishNow(logId: UUID)
}

enum ActiveWorkoutAutoAdvancePlanner {
    static func effectAfterWorkingSetCountChange(
        logId: UUID,
        oldCount: Int,
        newCount: Int,
        recommendedSets: Int,
        isAutoAdvanceHeld: Bool,
        isSlotPlaceholder: Bool,
        isSupersetLoggingContext: Bool,
        isRestCountdownActive: Bool,
        pendingAutoAdvanceLogId: UUID?
    ) -> ActiveWorkoutAutoAdvanceEffect {
        if pendingAutoAdvanceLogId == logId,
           recommendedSets > 0,
           newCount < recommendedSets {
            return .clearPending(logId)
        }

        guard recommendedSets > 0, newCount >= recommendedSets, newCount > oldCount else {
            return .none
        }
        guard !isAutoAdvanceHeld else { return .none }
        guard !isSlotPlaceholder else { return .none }
        guard !isSupersetLoggingContext else { return .none }

        if isRestCountdownActive {
            return .armPendingUntilRestEnds(logId: logId)
        }
        return .finishNow(logId: logId)
    }

    /// Rest-end fallback must never mark an exercise done; it only expands navigation.
    static func shouldRunPrimaryExpansionFallback(
        appliedPendingAutoAdvance: Bool,
        restEndLeaveHeld: Bool
    ) -> Bool {
        !appliedPendingAutoAdvance && !restEndLeaveHeld
    }

    /// Reopen auto-done completion when the triggering working set is removed and prescribed volume is no longer met.
    static func shouldRevertAutoDoneAfterTriggeringSetRemoved(
        exerciseIsCompleted: Bool,
        workingSetCount: Int,
        recommendedSets: Int,
        deletedSetWasProgressSet: Bool
    ) -> Bool {
        guard exerciseIsCompleted, deletedSetWasProgressSet else { return false }
        guard recommendedSets > 0 else { return false }
        return workingSetCount < recommendedSets
    }
}