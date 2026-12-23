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
            let matched = LimitationExerciseMatcher.matchingLimitations(
                exercise: candidate.exercise,
                displayName: displayName(candidate.exercise),
                limitations: limitations
            )
            switch match {
            case .none:
                recommended.append(candidate)
            case .modifyCapLoad(let regions):
                recommended.append(candidate)
                badges[candidate.exercise.id] = .modify(regions: regions, matching: matched)
            case .avoid(let regions):
                flaggedAvoid.append(candidate)
                badges[candidate.exercise.id] = .avoid(regions: regions, matching: matched)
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

    /// Similarity score stays primary so swap tier sections remain strongest →
    /// weakest. When scores tie, unilateral alternatives that load a sided
    /// limitation rank above bilateral work that still loads that limb.
    static func rankedForSidedLimitations(
        _ candidates: [(exercise: Exercise, score: Int)],
        limitations: [TrainingLimitation],
        displayName: (Exercise) -> String? = { _ in nil }
    ) -> [(exercise: Exercise, score: Int)] {
        let sided = limitations.filter { $0.status == .active && $0.side != .both }
        return candidates.enumerated().sorted { lhs, rhs in
            if lhs.element.score != rhs.element.score { return lhs.element.score > rhs.element.score }
            guard !sided.isEmpty else { return lhs.offset < rhs.offset }
            let leftRank = sidePreferenceRank(
                exercise: lhs.element.exercise,
                displayName: displayName(lhs.element.exercise),
                limitations: sided
            )
            let rightRank = sidePreferenceRank(
                exercise: rhs.element.exercise,
                displayName: displayName(rhs.element.exercise),
                limitations: sided
            )
            if leftRank != rightRank { return leftRank > rightRank }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// Higher is preferred, and only among exercises that match a left- or
    /// right-only limitation. Unrelated unilateral work is not boosted.
    static func sidePreferenceRank(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation]
    ) -> Int {
        let sided = limitations.filter { $0.status == .active && $0.side != .both }
        let match = LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: sided
        )
        guard case .none = match else {
            return exercise.isUnilateral ? 2 : 0
        }
        return 1
    }
}
