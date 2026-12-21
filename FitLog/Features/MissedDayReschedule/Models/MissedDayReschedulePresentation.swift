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

struct MissedDayRescheduleSessionUndo: Equatable, Sendable {
    var token: MissedDayRescheduleUndoToken
    var appliedOverrides: [String: ScheduleDayOverride]
    var priorFrozenByDayKey: [String: FrozenPlanDay]
    var touchedPastDayKeys: [String]
    var clearedSkipKeys: [String]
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

    /// Undo is valid only while every touched day still matches the applied override.
    static func undoIsStillValid(
        session: MissedDayRescheduleSessionUndo,
        currentOverrides: [String: ScheduleDayOverride]
    ) -> Bool {
        session.token.touchedDayKeys.allSatisfy { key in
            currentOverrides[key] == session.appliedOverrides[key]
        }
    }

    static func sessionUndo(
        applyResult: MissedDayRescheduleApplyResult,
        priorFrozen: [String: FrozenPlanDay],
        clearedSkipKeys: [String],
        now: Date,
        calendar: Calendar
    ) -> MissedDayRescheduleSessionUndo {
        var frozen: [String: FrozenPlanDay] = [:]
        var pastKeys: [String] = []
        let todayStart = calendar.startOfDay(for: now)
        for key in applyResult.undoToken.touchedDayKeys {
            if let day = priorFrozen[key] {
                frozen[key] = day
            }
            if let date = TrainingProgramState.date(fromDayKey: key, calendar: calendar),
               calendar.startOfDay(for: date) < todayStart {
                pastKeys.append(key)
            }
        }
        return MissedDayRescheduleSessionUndo(
            token: applyResult.undoToken,
            appliedOverrides: applyResult.dayOverrides,
            priorFrozenByDayKey: frozen,
            touchedPastDayKeys: pastKeys,
            clearedSkipKeys: clearedSkipKeys
        )
    }

    static func visibleWeekSchedule(
        now: Date,
        calendar: Calendar,
        resolve: (Date) -> ResolvedScheduleDay
    ) -> [String: ResolvedScheduleDay] {
        var visible: [String: ResolvedScheduleDay] = [:]
        for day in TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar) {
            visible[TrainingProgramState.dayKey(for: day, calendar: calendar)] = resolve(day)
        }
        return visible
    }

    /// Overlay the visible week so dynamic-program busy days, shifts, and frozen history match Plan.
    static func programMatchingVisibleSchedule(
        program: TrainingProgramState,
        visibleSchedule: [String: ResolvedScheduleDay],
        now: Date,
        calendar: Calendar
    ) -> TrainingProgramState {
        var next = program
        let todayStart = calendar.startOfDay(for: now)
        for (key, resolved) in visibleSchedule {
            switch resolved {
            case .rest:
                next.dayOverrides[key] = ScheduleDayOverride(intent: .rest)
            case .workout(let ref):
                next.dayOverrides[key] = ScheduleDayOverride(intent: .workout, planRef: ref)
            case .unscheduled:
                next.dayOverrides[key] = ScheduleDayOverride(intent: .rest)
            }
            if let date = TrainingProgramState.date(fromDayKey: key, calendar: calendar),
               calendar.startOfDay(for: date) < todayStart {
                next.frozenCalendarDays[key] = FrozenPlanDay(resolved: resolved)
            }
        }
        return next
    }

    static func evaluate(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workouts: [Workout],
        exercises: [Exercise],
        now: Date,
        calendar: Calendar,
        visibleSchedule: [String: ResolvedScheduleDay] = [:]
    ) -> (missed: [MissedTrainingDay], recommended: MissedDayRescheduleProposal?) {
        let evaluationProgram = visibleSchedule.isEmpty
            ? program
            : programMatchingVisibleSchedule(
                program: program,
                visibleSchedule: visibleSchedule,
                now: now,
                calendar: calendar
            )
        let workoutsById = MuscleRecoveryGuardrailNoticePresentation.workoutsById(workouts)
        let exercisesById = MuscleRecoveryGuardrailNoticePresentation.exercisesById(exercises)
        let missed = MissedDayRescheduleEngine.missedDays(
            program: evaluationProgram,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            now: now,
            calendar: calendar
        )
        let recommended = MissedDayRescheduleEngine.recommendedProposal(
            program: evaluationProgram,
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
