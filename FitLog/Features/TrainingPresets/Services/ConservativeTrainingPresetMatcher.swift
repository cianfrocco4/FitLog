//
//  ConservativeTrainingPresetMatcher.swift
//  FitLog
//
//  Catalog-aware flags and gentler alternatives. Active only while a preset is on.
//  Reuses LimitationExerciseMatcher name normalization.
//

import Foundation

enum ConservativeTrainingPresetMatcher {
    static let catalogAlternativeNames: [ConservativeTrainingPresetFlag: [String]] = [
        .supineFlatPress: [
            "Incline Dumbbell Press",
            "Incline Machine Press",
            "Incline Barbell Bench Press"
        ],
        .highImpactPlyometric: [
            "Dumbbell Step-Up",
            "Farmer Carry",
            "Goblet Squat"
        ],
        .maximalBraceLift: [
            "Goblet Squat",
            "Belt Squat",
            "Dumbbell Romanian Deadlift",
            "Seated Cable Row"
        ],
        .loadedCrunch: [
            "Dead Bug",
            "Bird Dog",
            "Plank",
            "Cable Pallof Press"
        ]
    ]

    static func flag(
        exercise: Exercise,
        displayName: String? = nil,
        kind: ConservativeTrainingPresetKind
    ) -> ConservativeTrainingPresetFlag? {
        guard kind.isActive else { return nil }
        let names = normalizedNames(exercise: exercise, displayName: displayName)
        for name in names {
            if let flag = flag(forNormalizedName: name) {
                return flag
            }
        }
        return nil
    }

    static func isFlagged(
        exercise: Exercise,
        displayName: String? = nil,
        kind: ConservativeTrainingPresetKind
    ) -> Bool {
        flag(exercise: exercise, displayName: displayName, kind: kind) != nil
    }

    static func suggestedAlternative(
        for exercise: Exercise,
        displayName: String? = nil,
        library: [Exercise],
        kind: ConservativeTrainingPresetKind,
        limitations: [TrainingLimitation] = [],
        candidateDisplayName: (Exercise) -> String? = { _ in nil }
    ) -> Exercise? {
        guard let flag = flag(exercise: exercise, displayName: displayName, kind: kind) else {
            return nil
        }
        let preferred = catalogAlternativeNames[flag] ?? []
        let catalog = Set(StrengthExerciseSeed.builtInNames.map { LimitationExerciseMatcher.normalize($0) })
        for name in preferred {
            let normalized = LimitationExerciseMatcher.normalize(name)
            guard catalog.contains(normalized) else { continue }
            if let match = library.first(where: {
                LimitationExerciseMatcher.normalize($0.name) == normalized
                    && $0.id != exercise.id
                    && isEligibleAlternative(
                        $0,
                        kind: kind,
                        limitations: limitations,
                        displayName: candidateDisplayName($0)
                    )
            }) {
                return match
            }
        }
        return library.first { candidate in
            candidate.id != exercise.id
                && candidate.modality == .strength
                && isEligibleAlternative(
                    candidate,
                    kind: kind,
                    limitations: limitations,
                    displayName: candidateDisplayName(candidate)
                )
                && sharesTrainingFocus(candidate, with: exercise)
        }
    }

    static func notice(
        for exercise: Exercise,
        displayName: String? = nil,
        library: [Exercise],
        kind: ConservativeTrainingPresetKind,
        limitations: [TrainingLimitation] = [],
        candidateDisplayName: (Exercise) -> String? = { _ in nil }
    ) -> ConservativeTrainingPresetNotice? {
        guard kind.isActive,
              flag(exercise: exercise, displayName: displayName, kind: kind) != nil else {
            return nil
        }
        let alternative = suggestedAlternative(
            for: exercise,
            displayName: displayName,
            library: library,
            kind: kind,
            limitations: limitations,
            candidateDisplayName: candidateDisplayName
        )
        let headline = ConservativeTrainingPresetCopy.flaggedCue
        let alternativeLine = alternative.map { "Suggested: \($0.name)." }
        let detail = [alternativeLine, ConservativeTrainingPresetCopy.disclaimer]
            .compactMap { $0 }
            .joined(separator: " ")
        return ConservativeTrainingPresetNotice(
            headline: headline,
            detail: detail,
            suggestedAlternativeName: alternative?.name,
            accessibilityLabel: "\(headline). \(detail)"
        )
    }

    private static func flag(forNormalizedName name: String) -> ConservativeTrainingPresetFlag? {
        if isSupineFlatPress(name) { return .supineFlatPress }
        if isHighImpactPlyometric(name) { return .highImpactPlyometric }
        if isLoadedCrunch(name) { return .loadedCrunch }
        if isMaximalBraceLift(name) { return .maximalBraceLift }
        return nil
    }

    private static func isSupineFlatPress(_ name: String) -> Bool {
        if containsKeyword(name, "incline") { return false }
        if containsKeyword(name, "floor press") { return false }
        let bench = containsKeyword(name, "bench press")
            || containsKeyword(name, "dumbbell bench")
            || containsKeyword(name, "smith machine bench")
        let decline = containsKeyword(name, "decline") && containsKeyword(name, "press")
        let closeGrip = containsKeyword(name, "close grip") && containsKeyword(name, "bench")
        return bench || decline || closeGrip
    }

    private static func isHighImpactPlyometric(_ name: String) -> Bool {
        let keywords = [
            "box jump", "jump squat", "jumping", "plyo", "plyometric",
            "burpee", "bound", "hop", "clap", "depth jump", "tuck jump"
        ]
        if keywords.contains(where: { containsKeyword(name, $0) }) {
            return true
        }
        return containsKeyword(name, "kettlebell swing")
    }

    private static func isLoadedCrunch(_ name: String) -> Bool {
        if containsKeyword(name, "dead bug") || containsKeyword(name, "plank") { return false }
        let keywords = [
            "crunch", "sit up", "situp", "ab wheel", "hanging leg raise",
            "hanging knee raise", "reverse crunch"
        ]
        return keywords.contains { containsKeyword(name, $0) }
    }

    private static func isMaximalBraceLift(_ name: String) -> Bool {
        if containsKeyword(name, "goblet") || containsKeyword(name, "belt squat") { return false }
        if containsKeyword(name, "romanian") || containsKeyword(name, "rdl") { return false }
        let squat = containsKeyword(name, "back squat")
            || containsKeyword(name, "low bar")
            || containsKeyword(name, "front squat")
            || containsKeyword(name, "safety bar squat")
            || containsKeyword(name, "zercher")
        let deadlift = containsKeyword(name, "deadlift")
            && !containsKeyword(name, "dumbbell")
        return squat || deadlift
    }

    private static func sharesTrainingFocus(_ candidate: Exercise, with exercise: Exercise) -> Bool {
        let shared = !Set(candidate.targetedMuscles).isDisjoint(with: Set(exercise.targetedMuscles))
        let samePattern = LimitationExerciseMatcher.inferredPattern(for: candidate)
            == LimitationExerciseMatcher.inferredPattern(for: exercise)
        return shared || samePattern
    }

    private static func normalizedNames(exercise: Exercise, displayName: String?) -> [String] {
        var names = [LimitationExerciseMatcher.normalize(exercise.name)]
        if let displayName {
            let normalized = LimitationExerciseMatcher.normalize(displayName)
            if !normalized.isEmpty, !names.contains(normalized) {
                names.append(normalized)
            }
        }
        return names
    }

    private static func isEligibleAlternative(
        _ exercise: Exercise,
        kind: ConservativeTrainingPresetKind,
        limitations: [TrainingLimitation],
        displayName: String?
    ) -> Bool {
        guard !isFlagged(exercise: exercise, displayName: displayName, kind: kind) else {
            return false
        }
        let match = LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations
        )
        if case .avoid = match { return false }
        return true
    }

    private static func containsKeyword(_ name: String, _ keyword: String) -> Bool {
        LimitationExerciseMatcher.containsKeyword(name, keyword)
    }
}
