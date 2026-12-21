//
//  ActiveWorkoutBannerArbitration.swift
//  FitLog
//
//  Picks at most one contextual banner above the focused exercise so the
//  current lift and set table stay the hero above the fold.
//

import Foundation

enum ActiveWorkoutContextualBanner: Equatable, Sendable {
    case unresolvedSlots(count: Int)
    case restComplete(message: String)
    case firstSet
    case nextExercise
}

enum ActiveWorkoutBannerArbitration {
    /// Priority: open template slots, rest-complete cue, then first-set / next-up
    /// coaching. Rest-timer chrome is separate and does not count as a banner.
    static func visibleBanner(
        unresolvedCount: Int,
        restCompleteMessage: String?,
        restTimerActive: Bool,
        sessionLoggedSetCount: Int,
        hasPrimaryExercise: Bool
    ) -> ActiveWorkoutContextualBanner? {
        if unresolvedCount > 0 {
            return .unresolvedSlots(count: unresolvedCount)
        }
        if let message = restCompleteMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
           !message.isEmpty {
            return .restComplete(message: message)
        }
        guard !restTimerActive else { return nil }
        if sessionLoggedSetCount == 0 {
            return .firstSet
        }
        if hasPrimaryExercise {
            return .nextExercise
        }
        return nil
    }

    static func unresolvedSlotsCopy(count: Int) -> String {
        count == 1
            ? "1 exercise still needs choosing"
            : "\(count) exercises still need choosing"
    }
}
