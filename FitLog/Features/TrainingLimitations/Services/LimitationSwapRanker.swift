//
//  LimitationSwapRanker.swift
//  FitLog
//
//  Pure partition of swap candidates against saved training limitations.
//

import Foundation

enum LimitationSwapRanker {
    struct Result: Equatable, Sendable {
        var recommended: [(exercise: Exercise, score: Int)]
        var flaggedAvoid: [(exercise: Exercise, score: Int)]
        var badges: [UUID: LimitationBadgeModel]
        var shouldPinPriorSubstitution: Bool
        var isEmptyRecommended: Bool

        static func == (lhs: Result, rhs: Result) -> Bool {
            lhs.recommended.map(\.exercise.id) == rhs.recommended.map(\.exercise.id)
                && lhs.recommended.map(\.score) == rhs.recommended.map(\.score)
                && lhs.flaggedAvoid.map(\.exercise.id) == rhs.flaggedAvoid.map(\.exercise.id)
                && lhs.flaggedAvoid.map(\.score) == rhs.flaggedAvoid.map(\.score)
                && lhs.badges == rhs.badges
                && lhs.shouldPinPriorSubstitution == rhs.shouldPinPriorSubstitution
                && lhs.isEmptyRecommended == rhs.isEmptyRecommended
        }
    }

    static func partition(
        candidates: [(exercise: Exercise, score: Int)],
        limitations: [TrainingLimitation],
        searchActive: Bool,
        displayName: (Exercise) -> String? = { _ in nil },
        priorSubstitutionID: UUID? = nil
    ) -> Result {
        _ = searchActive
        var recommended: [(exercise: Exercise, score: Int)] = []
        var flaggedAvoid: [(exercise: Exercise, score: Int)] = []
        var badges: [UUID: LimitationBadgeModel] = [:]

        for candidate in candidates {
            let match = LimitationExerciseMatcher.match(
                exercise: candidate.exercise,
                displayName: displayName(candidate.exercise),
                limitations: limitations
            )
            let sides = LimitationExerciseMatcher.matchedSides(
                exercise: candidate.exercise,
                displayName: displayName(candidate.exercise),
                limitations: limitations
            )
            switch match {
            case .none:
                recommended.append(candidate)
            case .modifyCapLoad(let regions):
                recommended.append(candidate)
                badges[candidate.exercise.id] = .modify(regions: regions, sides: sides)
            case .avoid(let regions):
                flaggedAvoid.append(candidate)
                badges[candidate.exercise.id] = .avoid(regions: regions, sides: sides)
            }
        }

        recommended = rankedForSidedLimitations(recommended, limitations: limitations, displayName: displayName)
        flaggedAvoid = rankedForSidedLimitations(flaggedAvoid, limitations: limitations, displayName: displayName)

        let priorAvoidMatched: Bool = {
            guard let priorSubstitutionID else { return false }
            if let prior = candidates.first(where: { $0.exercise.id == priorSubstitutionID }) {
                let match = LimitationExerciseMatcher.match(
                    exercise: prior.exercise,
                    displayName: displayName(prior.exercise),
                    limitations: limitations
                )
                if case .avoid = match { return true }
                return false
            }
            return flaggedAvoid.contains { $0.exercise.id == priorSubstitutionID }
        }()

        let shouldPin: Bool
        if priorSubstitutionID == nil {
            shouldPin = false
        } else {
            shouldPin = !priorAvoidMatched
        }

        return Result(
            recommended: recommended,
            flaggedAvoid: flaggedAvoid,
            badges: badges,
            shouldPinPriorSubstitution: shouldPin,
            isEmptyRecommended: recommended.isEmpty && !flaggedAvoid.isEmpty
        )
    }

    /// When any active limitation is left- or right-only, prefer unilateral
    /// alternatives (the lifter can train the unaffected side) over bilateral
    /// exercises that still load the affected limb. Ties keep the incoming score order.
    static func rankedForSidedLimitations(
        _ candidates: [(exercise: Exercise, score: Int)],
        limitations: [TrainingLimitation],
        displayName: (Exercise) -> String? = { _ in nil }
    ) -> [(exercise: Exercise, score: Int)] {
        let sided = limitations.contains { $0.status == .active && $0.side != .both }
        guard sided else { return candidates }
        return candidates.enumerated().sorted { lhs, rhs in
            let leftRank = sidePreferenceRank(
                exercise: lhs.element.exercise,
                displayName: displayName(lhs.element.exercise),
                limitations: limitations
            )
            let rightRank = sidePreferenceRank(
                exercise: rhs.element.exercise,
                displayName: displayName(rhs.element.exercise),
                limitations: limitations
            )
            if leftRank != rightRank { return leftRank > rightRank }
            if lhs.element.score != rhs.element.score { return lhs.element.score > rhs.element.score }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// Higher is preferred. Unilateral work ranks above unmatched bilateral work,
    /// which ranks above bilateral work that still loads a sided limitation.
    static func sidePreferenceRank(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation]
    ) -> Int {
        if exercise.isUnilateral { return 2 }
        let match = LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations
        )
        if case .none = match { return 1 }
        return 0
    }
}
