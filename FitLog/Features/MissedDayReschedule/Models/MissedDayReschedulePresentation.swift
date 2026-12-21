//
//  MissedDayReschedulePresentation.swift
//  FitLog
//
//  Compact prompt, before → after diff, apply, and undo presentation helpers.
//

import Foundation

struct MissedDayReschedulePromptPresentation: Equatable, Sendable {
    var isVisible: Bool
    var title: String
    var subtitle: String
    var accessibilityLabel: String
    var accessibilityHint: String

    static let hidden = MissedDayReschedulePromptPresentation(
        isVisible: false,
        title: "",
        subtitle: "",
        accessibilityLabel: "",
        accessibilityHint: ""
    )
}

struct MissedDayRescheduleDiffRowPresentation: Equatable, Sendable, Identifiable {
    var id: String
    var weekdayLabel: String
    var beforeName: String
    var afterName: String
    var summary: String
    var recoveryNote: String?
    var accessibilityLabel: String
}

struct MissedDayRescheduleDiffPresentation: Equatable, Sendable {
    var title: String
    var summary: String
    var kindLabel: String
    var rows: [MissedDayRescheduleDiffRowPresentation]
    var applyTitle: String
    var canApply: Bool
    var emptyMessage: String?
    var accessibilityLabel: String
}

struct MissedDayRescheduleUndoPresentation: Equatable, Sendable {
    var isVisible: Bool
    var message: String
    var undoTitle: String
    var accessibilityLabel: String
    var accessibilityHint: String

    static let hidden = MissedDayRescheduleUndoPresentation(
        isVisible: false,
        message: "",
        undoTitle: "",
        accessibilityLabel: "",
        accessibilityHint: ""
    )
}

enum MissedDayReschedulePresentation {
    static let promptHint = "Opens the before and after schedule for this week"
    static let applyTitle = "Apply"
    static let undoTitle = "Undo"
    static let undoMessage = "Schedule updated"
    static let sheetTitle = "Reschedule"

    static func prompt(
        missedDays: [MissedTrainingDay],
        recommended: MissedDayRescheduleProposal?
    ) -> MissedDayReschedulePromptPresentation {
        guard !missedDays.isEmpty else { return .hidden }
        let title: String
        if missedDays.count == 1, let first = missedDays.first {
            title = "Missed \(first.workoutName)"
        } else {
            title = "\(missedDays.count) missed sessions"
        }
        let subtitle = recommended?.summary ?? "Review a one-tap reschedule for this week."
        return MissedDayReschedulePromptPresentation(
            isVisible: true,
            title: title,
            subtitle: subtitle,
            accessibilityLabel: "\(title). \(subtitle)",
            accessibilityHint: promptHint
        )
    }

    static func diff(from proposal: MissedDayRescheduleProposal) -> MissedDayRescheduleDiffPresentation {
        let rows = proposal.diffs.map(row(from:))
        let canApply = proposal.kind != .noOp && !proposal.overridePatch.isEmpty
        return MissedDayRescheduleDiffPresentation(
            title: sheetTitle,
            summary: proposal.summary,
            kindLabel: kindLabel(proposal.kind),
            rows: rows,
            applyTitle: applyTitle,
            canApply: canApply,
            emptyMessage: canApply ? nil : proposal.summary,
            accessibilityLabel: "\(kindLabel(proposal.kind)). \(proposal.summary)"
        )
    }

    static func undoBanner(hasUndoToken: Bool) -> MissedDayRescheduleUndoPresentation {
        guard hasUndoToken else { return .hidden }
        return MissedDayRescheduleUndoPresentation(
            isVisible: true,
            message: undoMessage,
            undoTitle: undoTitle,
            accessibilityLabel: "\(undoMessage). \(undoTitle)",
            accessibilityHint: "Restores the schedule from before this reschedule"
        )
    }

    static func kindLabel(_ kind: MissedDayRescheduleKind) -> String {
        switch kind {
        case .shiftToOpenDay:
            return "Move to an open day"
        case .swapWithFresherDay:
            return "Move to a later training day"
        case .pushForward:
            return "Push remaining sessions forward"
        case .noOp:
            return "No open day left"
        }
    }

    static func applying(
        proposal: MissedDayRescheduleProposal,
        to dayOverrides: [String: ScheduleDayOverride]
    ) -> MissedDayRescheduleApplyResult {
        MissedDayRescheduleEngine.apply(proposal: proposal, to: dayOverrides)
    }

    static func undoing(
        token: MissedDayRescheduleUndoToken,
        dayOverrides: [String: ScheduleDayOverride]
    ) -> [String: ScheduleDayOverride] {
        MissedDayRescheduleEngine.undo(token: token, dayOverrides: dayOverrides)
    }

    static func evaluate(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workouts: [Workout],
        exercises: [Exercise],
        now: Date,
        calendar: Calendar
    ) -> (missed: [MissedTrainingDay], recommended: MissedDayRescheduleProposal?) {
        let workoutsById = MuscleRecoveryGuardrailNoticePresentation.workoutsById(workouts)
        let exercisesById = MuscleRecoveryGuardrailNoticePresentation.exercisesById(exercises)
        let missed = MissedDayRescheduleEngine.missedDays(
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            now: now,
            calendar: calendar
        )
        let recommended = MissedDayRescheduleEngine.recommendedProposal(
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        )
        return (missed, recommended)
    }

    private static func row(from diff: MissedDayRescheduleDayDiff) -> MissedDayRescheduleDiffRowPresentation {
        let note: String?
        if diff.recoveryWarningResolved {
            note = "Recovery warning clears"
        } else if diff.recoveryWarningIntroduced {
            note = "Recovery warning appears"
        } else {
            note = nil
        }
        var accessibility = "\(diff.summary)"
        if let note {
            accessibility += ". \(note)"
        }
        return MissedDayRescheduleDiffRowPresentation(
            id: diff.dayKey,
            weekdayLabel: weekdayLabel(from: diff),
            beforeName: diff.before.displayName,
            afterName: diff.after.displayName,
            summary: diff.summary,
            recoveryNote: note,
            accessibilityLabel: accessibility
        )
    }

    private static func weekdayLabel(from diff: MissedDayRescheduleDayDiff) -> String {
        if let range = diff.summary.range(of: ":") {
            return String(diff.summary[..<range.lowerBound])
        }
        return diff.dayKey
    }
}
