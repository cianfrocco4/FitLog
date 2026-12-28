//
//  ConservativeTrainingPresetSwapRanker.swift
//  FitLog
//
//  Partitions swap candidates while a conservative preset is active.
//  Off returns the incoming limitation ranking unchanged.
//

import Foundation

enum ConservativeTrainingPresetSwapRanker {
    struct Result: Equatable, Sendable {
        var recommended: [(exercise: Exercise, score: Int)]
        var flaggedAvoid: [(exercise: Exercise, score: Int)]
        var limitationBadges: [UUID: LimitationBadgeModel]
        var presetFlagged: [(exercise: Exercise, score: Int)]
        var suggestedAlternativeIDs: Set<UUID>
        var shouldPinPriorSubstitution: Bool
        var isEmptyRecommended: Bool

        static func == (lhs: Result, rhs: Result) -> Bool {
            lhs.recommended.map(\.exercise.id) == rhs.recommended.map(\.exercise.id)
                && lhs.recommended.map(\.score) == rhs.recommended.map(\.score)
                && lhs.flaggedAvoid.map(\.exercise.id) == rhs.flaggedAvoid.map(\.exercise.id)
                && lhs.presetFlagged.map(\.exercise.id) == rhs.presetFlagged.map(\.exercise.id)
                && lhs.limitationBadges == rhs.limitationBadges
                && lhs.suggestedAlternativeIDs == rhs.suggestedAlternativeIDs
                && lhs.shouldPinPriorSubstitution == rhs.shouldPinPriorSubstitution
                && lhs.isEmptyRecommended == rhs.isEmptyRecommended
        }
    }

    static func apply(
        limitationResult: LimitationSwapRanker.Result,
        kind: ConservativeTrainingPresetKind,
        library: [Exercise],
        baseline: Exercise? = nil,
        displayName: (Exercise) -> String? = { _ in nil }
    ) -> Result {
        guard kind.isActive else {
            return Result(
                recommended: limitationResult.recommended,
                flaggedAvoid: limitationResult.flaggedAvoid,
                limitationBadges: limitationResult.badges,
                presetFlagged: [],
                suggestedAlternativeIDs: [],
                shouldPinPriorSubstitution: limitationResult.shouldPinPriorSubstitution,
                isEmptyRecommended: limitationResult.isEmptyRecommended
            )
        }

        var recommended: [(exercise: Exercise, score: Int)] = []
        var presetFlagged: [(exercise: Exercise, score: Int)] = []
        for candidate in limitationResult.recommended {
            if ConservativeTrainingPresetMatcher.isFlagged(
                exercise: candidate.exercise,
                displayName: displayName(candidate.exercise),
                kind: kind
            ) {
                presetFlagged.append(candidate)
            } else {
                recommended.append(candidate)
            }
        }

        var suggestedIDs = Set<UUID>()
        if let baseline,
           let alternative = ConservativeTrainingPresetMatcher.suggestedAlternative(
            for: baseline,
            displayName: displayName(baseline),
            library: library,
            kind: kind
           ) {
            suggestedIDs.insert(alternative.id)
            recommended = boost(alternativeID: alternative.id, in: recommended)
        }

        return Result(
            recommended: recommended,
            flaggedAvoid: limitationResult.flaggedAvoid,
            limitationBadges: limitationResult.badges,
            presetFlagged: presetFlagged,
            suggestedAlternativeIDs: suggestedIDs,
            shouldPinPriorSubstitution: limitationResult.shouldPinPriorSubstitution,
            isEmptyRecommended: recommended.isEmpty && (!limitationResult.flaggedAvoid.isEmpty || !presetFlagged.isEmpty)
        )
    }

    private static func boost(
        alternativeID: UUID,
        in recommended: [(exercise: Exercise, score: Int)]
    ) -> [(exercise: Exercise, score: Int)] {
        guard let index = recommended.firstIndex(where: { $0.exercise.id == alternativeID }) else {
            return recommended
        }
        var next = recommended
        let item = next.remove(at: index)
        next.insert(item, at: 0)
        return next
    }
}
