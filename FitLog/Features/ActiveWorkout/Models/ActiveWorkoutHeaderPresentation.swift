//
//  ActiveWorkoutHeaderPresentation.swift
//  FitLog
//
//  Single Active Workout header: title, elapsed timer, optional rest pill,
//  one overflow menu, and one Finish control.
//

import Foundation

enum ActiveWorkoutHeaderOverflowAction: String, Equatable, Sendable, CaseIterable {
    case pauseResume
    case workoutNotes
    case reorder
    case discard

    var title: String {
        switch self {
        case .pauseResume:
            return "Pause workout"
        case .workoutNotes:
            return "Workout notes"
        case .reorder:
            return "Reorder"
        case .discard:
            return "Discard"
        }
    }
}

struct ActiveWorkoutHeaderPresentation: Equatable, Sendable {
    let title: String
    let elapsedFormatted: String
    let restPillText: String?
    let overflowActions: [ActiveWorkoutHeaderOverflowAction]
    let overflowAccessibilityLabel: String
    let finishTitle: String
    let finishAccessibilityLabel: String
    let titleCount: Int
    let finishCount: Int
    let overflowCount: Int
    let showsUnderlyingPlanChrome: Bool
    let finishForegroundToken: String
    let finishMinimumContrastRatio: Double
    let finishHitTarget: Double
    let isPaused: Bool
    /// Rest countdown lives on the header pill. A second stacked rest bar is never shown.
    let showsStackedRestTimerBar: Bool
    let showsRestSkipControls: Bool

    static let finishMinimumContrastRatio: Double = 4.5
    static let finishHitTargetPoints: Double = 44
    static let finishForegroundToken = "primaryText"

    static func make(
        workoutTitle: String,
        elapsedFormatted: String,
        remainingRestSeconds: Int,
        isPaused: Bool,
        isSheetExpanded: Bool,
        isRestActive: Bool? = nil
    ) -> ActiveWorkoutHeaderPresentation {
        let trimmedTitle = workoutTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle.isEmpty ? "Workout" : trimmedTitle
        let restActive = isRestActive ?? (remainingRestSeconds > 0)
        let restPillText: String? = ActiveWorkoutTimerIsolation.restPillText(remainingSeconds: remainingRestSeconds)
            ?? (restActive ? "Rest" : nil)
        let overflowActions: [ActiveWorkoutHeaderOverflowAction] = [
            .pauseResume,
            .workoutNotes,
            .reorder,
            .discard
        ]

        return ActiveWorkoutHeaderPresentation(
            title: title,
            elapsedFormatted: elapsedFormatted,
            restPillText: restPillText,
            overflowActions: overflowActions,
            overflowAccessibilityLabel: "Workout actions",
            finishTitle: "Finish",
            finishAccessibilityLabel: "Finish workout",
            titleCount: 1,
            finishCount: 1,
            overflowCount: 1,
            showsUnderlyingPlanChrome: !isSheetExpanded,
            finishForegroundToken: finishForegroundToken,
            finishMinimumContrastRatio: finishMinimumContrastRatio,
            finishHitTarget: finishHitTargetPoints,
            isPaused: isPaused,
            showsStackedRestTimerBar: false,
            showsRestSkipControls: restActive
        )
    }

    func overflowTitle(for action: ActiveWorkoutHeaderOverflowAction) -> String {
        if action == .pauseResume {
            return isPaused ? "Resume workout" : "Pause workout"
        }
        return action.title
    }
}

enum ActiveWorkoutUnderlyingChromePolicy {
    /// Hide the plan nav bar (`Edit`, workout title, red `Finish`, overflow)
    /// while the Active Workout sheet is expanded so it cannot peek or stack.
    static func suppressesUnderlyingPlanChrome(
        isSheetPresented: Bool,
        isSheetExpanded: Bool
    ) -> Bool {
        isSheetPresented && isSheetExpanded
    }
}
