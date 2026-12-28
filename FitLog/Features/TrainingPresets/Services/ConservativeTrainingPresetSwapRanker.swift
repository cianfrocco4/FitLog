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
        displayName: (Exercise) -> String? = { _ in nil },
        priorSubstitutionID: UUID? = nil,
        limitations: [TrainingLimitation] = []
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
            kind: kind,
            limitations: limitations,
            candidateDisplayName: displayName
           ) {
            suggestedIDs.insert(alternative.id)
            recommended = boost(alternativeID: alternative.id, in: recommended)
        }

        let shouldPinPrior = limitationResult.shouldPinPriorSubstitution
            && !isPresetFlaggedPrior(
                priorSubstitutionID: priorSubstitutionID,
                limitationResult: limitationResult,
                presetFlagged: presetFlagged,
                library: library,
                kind: kind,
                displayName: displayName
            )

        return Result(
            recommended: recommended,
            flaggedAvoid: limitationResult.flaggedAvoid,
            limitationBadges: limitationResult.badges,
            presetFlagged: presetFlagged,
            suggestedAlternativeIDs: suggestedIDs,
            shouldPinPriorSubstitution: shouldPinPrior,
            isEmptyRecommended: recommended.isEmpty && (!limitationResult.flaggedAvoid.isEmpty || !presetFlagged.isEmpty)
        )
    }

    private static func isPresetFlaggedPrior(
        priorSubstitutionID: UUID?,
        limitationResult: LimitationSwapRanker.Result,
        presetFlagged: [(exercise: Exercise, score: Int)],
        library: [Exercise],
        kind: ConservativeTrainingPresetKind,
        displayName: (Exercise) -> String?
    ) -> Bool {
        guard let priorSubstitutionID else { return false }
        if presetFlagged.contains(where: { $0.exercise.id == priorSubstitutionID }) {
            return true
        }
        let prior = library.first { $0.id == priorSubstitutionID }
            ?? limitationResult.recommended.first { $0.exercise.id == priorSubstitutionID }?.exercise
            ?? limitationResult.flaggedAvoid.first { $0.exercise.id == priorSubstitutionID }?.exercise
        guard let prior else { return false }
        return ConservativeTrainingPresetMatcher.isFlagged(
            exercise: prior,
            displayName: displayName(prior),
            kind: kind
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
