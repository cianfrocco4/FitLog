//
//  InlineSetCompletionPolicy.swift
//  FitLog
//
//  Resolves 1-tap inline set completion: current draft edits win; otherwise
//  fall back to the matching previous-session (Prev) values.
//

import Foundation

struct InlineSetCompletionDraft: Equatable, Sendable {
    var displayWeight: Double
    var reps: Int
    var leftDisplayWeight: Double
    var leftReps: Int
    var rightDisplayWeight: Double
    var rightReps: Int
    var isUnilateral: Bool
    var bodyweightMode: Bool
    var setType: ExerciseSetType
    /// True when the lifter picked a type on the badge or chip bar.
    var setTypeIsExplicit: Bool = false
}

struct InlineSetPrevFallback: Equatable, Sendable {
    var storedPounds: Double
    var reps: Int
    var setType: ExerciseSetType
    var unilateral: UnilateralSetEntry?
}

enum InlineSetCompletionSource: Equatable, Sendable {
    case draft
    case previous
}

struct InlineSetCompletionResolution: Equatable, Sendable {
    var draft: InlineSetCompletionDraft
    var source: InlineSetCompletionSource
}

enum InlineSetCompletionPolicy {
    /// Draft reps (or either unilateral side) count as an explicit edit / prefill.
    static func draftHasWork(_ draft: InlineSetCompletionDraft) -> Bool {
        if draft.isUnilateral {
            return draft.leftReps > 0 || draft.rightReps > 0
        }
        return draft.reps > 0
    }

    static func canComplete(
        draft: InlineSetCompletionDraft,
        previous: InlineSetPrevFallback?
    ) -> Bool {
        if draftHasWork(draft) { return true }
        return previousIsUsable(previous, isUnilateral: draft.isUnilateral)
    }

    /// Prefer the current inline draft when it already has reps. Otherwise copy
    /// Prev values so a single check tap can log without opening `LogSetView`.
    static func resolve(
        draft: InlineSetCompletionDraft,
        previous: InlineSetPrevFallback?,
        unit: WeightDisplayUnit
    ) -> InlineSetCompletionResolution? {
        if draftHasWork(draft) {
            return InlineSetCompletionResolution(draft: sanitized(draft), source: .draft)
        }
        guard let previous, previousIsUsable(previous, isUnilateral: draft.isUnilateral) else {
            return nil
        }
        return InlineSetCompletionResolution(
            draft: applying(previous: previous, onto: draft, unit: unit),
            source: .previous
        )
    }

    static func previousFallback(from set: LoggedSet?) -> InlineSetPrevFallback? {
        guard let set, let fill = PreviousSetColumnLookup.fillValues(from: set) else { return nil }
        return InlineSetPrevFallback(
            storedPounds: fill.storedPounds,
            reps: fill.reps,
            setType: fill.setType,
            unilateral: set.unilateral
        )
    }

    // MARK: - Private

    private static func previousIsUsable(
        _ previous: InlineSetPrevFallback?,
        isUnilateral: Bool
    ) -> Bool {
        guard let previous else { return false }
        if isUnilateral, let entry = previous.unilateral {
            return entry.hasAnyWork
        }
        return previous.reps > 0
    }

    private static func sanitized(_ draft: InlineSetCompletionDraft) -> InlineSetCompletionDraft {
        var next = draft
        next.reps = InlineSetStepperMath.adjustedReps(draft.reps, delta: 0, setType: draft.setType)
        next.leftReps = InlineSetStepperMath.adjustedReps(draft.leftReps, delta: 0, setType: draft.setType)
        next.rightReps = InlineSetStepperMath.adjustedReps(draft.rightReps, delta: 0, setType: draft.setType)
        if !draft.bodyweightMode {
            next.displayWeight = max(0, draft.displayWeight.isFinite ? draft.displayWeight : 0)
        }
        next.leftDisplayWeight = max(0, draft.leftDisplayWeight.isFinite ? draft.leftDisplayWeight : 0)
        next.rightDisplayWeight = max(0, draft.rightDisplayWeight.isFinite ? draft.rightDisplayWeight : 0)
        return next
    }

    private static func applying(
        previous: InlineSetPrevFallback,
        onto draft: InlineSetCompletionDraft,
        unit: WeightDisplayUnit
    ) -> InlineSetCompletionDraft {
        var next = draft
        let display = WeightStoreConversion.displayValue(storedPounds: previous.storedPounds, unit: unit)
        // Untouched Working defaults may inherit Prev, including timed holds.
        // Template-seeded AMRAP / failure / timed types and explicit badge or
        // chip choices, including Working, stay on the visible draft type.
        let keepDraftType = draft.setTypeIsExplicit || draft.setType != .working
        next.setType = keepDraftType
            ? draft.setType
            : PreviousSetColumnLookup.resolvedFillSetType(
                current: draft.setType,
                previous: previous.setType
            )

        if draft.isUnilateral {
            if let entry = previous.unilateral, entry.hasAnyWork {
                next.leftDisplayWeight = max(
                    0,
                    WeightStoreConversion.displayValue(storedPounds: entry.leftWeight, unit: unit)
                )
                next.leftReps = InlineSetStepperMath.adjustedReps(entry.leftReps, delta: 0, setType: next.setType)
                next.rightDisplayWeight = max(
                    0,
                    WeightStoreConversion.displayValue(storedPounds: entry.rightWeight, unit: unit)
                )
                next.rightReps = InlineSetStepperMath.adjustedReps(entry.rightReps, delta: 0, setType: next.setType)
                next.reps = max(next.leftReps, next.rightReps)
                next.displayWeight = max(next.leftDisplayWeight, next.rightDisplayWeight)
            } else {
                let load = max(0, display)
                next.leftDisplayWeight = load
                next.rightDisplayWeight = load
                next.leftReps = InlineSetStepperMath.adjustedReps(previous.reps, delta: 0, setType: next.setType)
                next.rightReps = next.leftReps
                next.displayWeight = load
                next.reps = next.leftReps
            }
            return next
        }

        next.reps = InlineSetStepperMath.adjustedReps(previous.reps, delta: 0, setType: next.setType)
        if draft.bodyweightMode || display < 0 {
            next.displayWeight = display
            next.bodyweightMode = true
        } else {
            next.displayWeight = max(0, display)
            next.bodyweightMode = false
        }
        return next
    }
}
