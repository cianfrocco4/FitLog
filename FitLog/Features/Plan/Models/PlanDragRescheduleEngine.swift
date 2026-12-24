//
//  PlanDragRescheduleEngine.swift
//  FitLog
//
//  Pure move / swap / undo math for dragging a planned workout onto another day.
//  Persistence stays on existing day-override maps.
//

import Foundation

enum PlanDragRescheduleKind: String, Equatable, Sendable {
    case noOp
    case moved
    case swapped
}

struct PlanDragRescheduleUndo: Equatable, Sendable {
    var priorOverrides: [String: ScheduleDayOverride]
    var appliedOverrides: [String: ScheduleDayOverride]
    var sourceDayKey: String
    var targetDayKey: String
    var message: String
}

struct PlanDragRescheduleResult: Equatable, Sendable {
    var kind: PlanDragRescheduleKind
    var overrides: [String: ScheduleDayOverride]
    var undo: PlanDragRescheduleUndo?
    var didChange: Bool { kind != .noOp }
}

enum PlanDragRescheduleEngine {
    static let undoTitle = "Undo"
    static let undoHint = "Restores the schedule from before this move"

    /// Moves a planned workout onto another day.
    /// Same-day drops are a no-op. Empty / rest / unscheduled targets receive the workout
    /// and the source becomes rest. Occupied targets swap the two assignments.
    static func apply(
        sourceDayKey: String,
        targetDayKey: String,
        sourceResolved: ResolvedScheduleDay,
        targetResolved: ResolvedScheduleDay,
        currentOverrides: [String: ScheduleDayOverride],
        sourceLabel: String = "Workout",
        targetLabel: String = "Workout"
    ) -> PlanDragRescheduleResult {
        guard sourceDayKey != targetDayKey else {
            return PlanDragRescheduleResult(kind: .noOp, overrides: currentOverrides, undo: nil)
        }
        guard case .workout(let sourceRef) = sourceResolved else {
            return PlanDragRescheduleResult(kind: .noOp, overrides: currentOverrides, undo: nil)
        }

        var next = currentOverrides
        let kind: PlanDragRescheduleKind
        let message: String

        switch targetResolved {
        case .workout(let targetRef):
            next[sourceDayKey] = ScheduleDayOverride(intent: .workout, planRef: targetRef)
            next[targetDayKey] = ScheduleDayOverride(intent: .workout, planRef: sourceRef)
            kind = .swapped
            message = "Swapped \(sourceLabel) and \(targetLabel)"
        case .rest, .unscheduled:
            next[targetDayKey] = ScheduleDayOverride(intent: .workout, planRef: sourceRef)
            next[sourceDayKey] = ScheduleDayOverride(intent: .rest)
            kind = .moved
            message = "Moved \(sourceLabel)"
        }

        let undo = PlanDragRescheduleUndo(
            priorOverrides: currentOverrides,
            appliedOverrides: next,
            sourceDayKey: sourceDayKey,
            targetDayKey: targetDayKey,
            message: message
        )
        return PlanDragRescheduleResult(kind: kind, overrides: next, undo: undo)
    }

    static func undoIsStillValid(
        undo: PlanDragRescheduleUndo,
        currentOverrides: [String: ScheduleDayOverride]
    ) -> Bool {
        currentOverrides == undo.appliedOverrides
    }

    /// Restores the exact override map captured before the move.
    static func undoing(
        undo: PlanDragRescheduleUndo,
        currentOverrides: [String: ScheduleDayOverride]
    ) -> [String: ScheduleDayOverride] {
        guard undoIsStillValid(undo: undo, currentOverrides: currentOverrides) else {
            return currentOverrides
        }
        return undo.priorOverrides
    }

    static func undoBanner(undo: PlanDragRescheduleUndo?) -> PlanDragRescheduleUndoPresentation {
        guard let undo else { return .hidden }
        return PlanDragRescheduleUndoPresentation(
            isVisible: true,
            message: undo.message,
            undoTitle: undoTitle,
            accessibilityLabel: "\(undo.message). Undo available.",
            accessibilityHint: undoHint
        )
    }
}

struct PlanDragRescheduleUndoPresentation: Equatable, Sendable {
    var isVisible: Bool
    var message: String
    var undoTitle: String
    var accessibilityLabel: String
    var accessibilityHint: String

    static let hidden = PlanDragRescheduleUndoPresentation(
        isVisible: false,
        message: "",
        undoTitle: "",
        accessibilityLabel: "",
        accessibilityHint: ""
    )
}
