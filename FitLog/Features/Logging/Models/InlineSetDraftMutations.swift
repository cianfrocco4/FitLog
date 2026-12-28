//
//  InlineSetDraftMutations.swift
//  FitLog
//
//  Applies inline stepper deltas and Prev-fallback completion values onto
//  `SetEntryDraftStore` without talking to persistence.
//

import Foundation

@MainActor
enum InlineSetDraftMutations {
    static func snapshot(
        store: SetEntryDraftStore,
        logId: UUID,
        isUnilateral: Bool,
        netDisplayWeight: Double
    ) -> InlineSetCompletionDraft {
        InlineSetCompletionDraft(
            displayWeight: netDisplayWeight,
            reps: store.repsByLogId[logId] ?? 0,
            leftDisplayWeight: store.leftWeightByLogId[logId] ?? 0,
            leftReps: store.leftRepsByLogId[logId] ?? 0,
            rightDisplayWeight: store.rightWeightByLogId[logId] ?? 0,
            rightReps: store.rightRepsByLogId[logId] ?? 0,
            isUnilateral: isUnilateral,
            bodyweightMode: store.bodyweightModeLogIds.contains(logId),
            setType: store.setTypeByLogId[logId] ?? .working,
            setTypeIsExplicit: store.explicitSetTypeLogIds.contains(logId)
        )
    }

    static func apply(
        resolution: InlineSetCompletionResolution,
        to store: SetEntryDraftStore,
        logId: UUID,
        formatWeight: (Double) -> String,
        formatReps: (Int) -> String
    ) {
        let resolved = resolution.draft
        if resolved.isUnilateral {
            store.leftWeightByLogId[logId] = resolved.leftDisplayWeight
            store.leftRepsByLogId[logId] = resolved.leftReps
            store.rightWeightByLogId[logId] = resolved.rightDisplayWeight
            store.rightRepsByLogId[logId] = resolved.rightReps
            store.leftWeightTextByLogId[logId] = formatWeight(resolved.leftDisplayWeight)
            store.leftRepsTextByLogId[logId] = formatReps(resolved.leftReps)
            store.rightWeightTextByLogId[logId] = formatWeight(resolved.rightDisplayWeight)
            store.rightRepsTextByLogId[logId] = formatReps(resolved.rightReps)
        }
        if resolved.bodyweightMode {
            store.bodyweightModeLogIds.insert(logId)
            if resolved.displayWeight < 0 {
                store.bodyweightAddedByLogId[logId] = 0
                store.bodyweightAssistedByLogId[logId] = abs(resolved.displayWeight)
                store.weightByLogId[logId] = 0
            } else {
                store.bodyweightAddedByLogId[logId] = resolved.displayWeight
                store.bodyweightAssistedByLogId[logId] = 0
                store.weightByLogId[logId] = 0
            }
        } else if !resolved.isUnilateral {
            store.bodyweightModeLogIds.remove(logId)
            store.weightByLogId[logId] = max(0, resolved.displayWeight)
        }
        store.repsByLogId[logId] = resolved.reps
        store.setTypeByLogId[logId] = resolved.setType
        store.weightTextByLogId[logId] = formatWeight(store.weightByLogId[logId] ?? 0)
        store.repsTextByLogId[logId] = formatReps(store.repsByLogId[logId] ?? 0)
        store.bodyweightAddedTextByLogId[logId] = formatWeight(store.bodyweightAddedByLogId[logId] ?? 0)
        store.bodyweightAssistedTextByLogId[logId] = formatWeight(store.bodyweightAssistedByLogId[logId] ?? 0)
        store.initializedLogIds.insert(logId)
    }

    static func adjustWeight(
        store: SetEntryDraftStore,
        logId: UUID,
        delta: Double,
        unit: WeightDisplayUnit,
        bodyweightAdded: Bool,
        formatWeight: (Double) -> String
    ) {
        if bodyweightAdded {
            let next = InlineSetStepperMath.adjustedWeight(
                store.bodyweightAddedByLogId[logId] ?? 0,
                delta: delta,
                unit: unit
            )
            store.bodyweightAddedByLogId[logId] = next
            store.bodyweightAddedTextByLogId[logId] = formatWeight(next)
        } else {
            let next = InlineSetStepperMath.adjustedWeight(
                store.weightByLogId[logId] ?? 0,
                delta: delta,
                unit: unit
            )
            store.weightByLogId[logId] = next
            store.weightTextByLogId[logId] = formatWeight(next)
        }
    }

    static func adjustAssisted(
        store: SetEntryDraftStore,
        logId: UUID,
        delta: Double,
        unit: WeightDisplayUnit,
        formatWeight: (Double) -> String
    ) {
        let next = InlineSetStepperMath.adjustedWeight(
            store.bodyweightAssistedByLogId[logId] ?? 0,
            delta: delta,
            unit: unit
        )
        store.bodyweightAssistedByLogId[logId] = next
        store.bodyweightAssistedTextByLogId[logId] = formatWeight(next)
    }

    static func adjustReps(
        store: SetEntryDraftStore,
        logId: UUID,
        delta: Int,
        formatReps: (Int) -> String
    ) {
        let setType = store.setTypeByLogId[logId] ?? .working
        let next = InlineSetStepperMath.adjustedReps(
            store.repsByLogId[logId] ?? 0,
            delta: delta,
            setType: setType
        )
        store.repsByLogId[logId] = next
        store.repsTextByLogId[logId] = formatReps(next)
    }

    static func adjustUnilateralWeight(
        store: SetEntryDraftStore,
        logId: UUID,
        side: ExerciseSide,
        delta: Double,
        unit: WeightDisplayUnit,
        formatWeight: (Double) -> String,
        allowsNegative: Bool = false
    ) {
        switch side {
        case .left:
            let next = InlineSetStepperMath.adjustedWeight(
                store.leftWeightByLogId[logId] ?? 0,
                delta: delta,
                unit: unit,
                allowsNegative: allowsNegative
            )
            store.leftWeightByLogId[logId] = next
            store.leftWeightTextByLogId[logId] = formatWeight(next)
        case .right:
            let next = InlineSetStepperMath.adjustedWeight(
                store.rightWeightByLogId[logId] ?? 0,
                delta: delta,
                unit: unit,
                allowsNegative: allowsNegative
            )
            store.rightWeightByLogId[logId] = next
            store.rightWeightTextByLogId[logId] = formatWeight(next)
        }
    }

    static func adjustUnilateralReps(
        store: SetEntryDraftStore,
        logId: UUID,
        side: ExerciseSide,
        delta: Int,
        formatReps: (Int) -> String
    ) {
        let setType = store.setTypeByLogId[logId] ?? .working
        switch side {
        case .left:
            let next = InlineSetStepperMath.adjustedReps(
                store.leftRepsByLogId[logId] ?? 0,
                delta: delta,
                setType: setType
            )
            store.leftRepsByLogId[logId] = next
            store.leftRepsTextByLogId[logId] = formatReps(next)
        case .right:
            let next = InlineSetStepperMath.adjustedReps(
                store.rightRepsByLogId[logId] ?? 0,
                delta: delta,
                setType: setType
            )
            store.rightRepsByLogId[logId] = next
            store.rightRepsTextByLogId[logId] = formatReps(next)
        }
    }
}
