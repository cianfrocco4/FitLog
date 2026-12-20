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
            switch match {
            case .none:
                recommended.append(candidate)
            case .modifyCapLoad(let regions):
                recommended.append(candidate)
                badges[candidate.exercise.id] = .modify(regions: regions)
            case .avoid(let regions):
                flaggedAvoid.append(candidate)
                badges[candidate.exercise.id] = .avoid(regions: regions)
            }
        }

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
}
