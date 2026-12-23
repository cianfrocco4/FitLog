//
//  LimitationExerciseMatcher.swift
//  FitLog
//
//  Pure matching of saved training limitations against library exercises.
//  Foundation only — no persistence or UI.
//

import Foundation

enum LimitationMatch: Equatable, Sendable {
    case none
    case modifyCapLoad(regions: [LimitationBodyRegion])
    case avoid(regions: [LimitationBodyRegion])
}

enum LimitationExerciseMatcher {
    static func match(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> LimitationMatch {
        var avoidRegions: [LimitationBodyRegion] = []
        var modifyRegions: [LimitationBodyRegion] = []

        for limitation in matchingLimitations(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations,
            loggedSide: loggedSide,
            isUnilateral: isUnilateral
        ) {
            switch limitation.mode {
            case .avoid:
                avoidRegions.append(limitation.region)
            case .modifyCapLoad:
                modifyRegions.append(limitation.region)
            }
        }

        let matchedRegions = sortedUniqueRegions(avoidRegions + modifyRegions)
        if !avoidRegions.isEmpty {
            return .avoid(regions: matchedRegions)
        }
        if !modifyRegions.isEmpty {
            return .modifyCapLoad(regions: matchedRegions)
        }
        return .none
    }

    /// Active limitations that match this exercise. When `loggedSide` is set on a
    /// unilateral exercise, left / right limitations apply only to that side.
    /// Bilateral exercises ignore side and still flag for any matching limitation.
    static func matchingLimitations(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> [TrainingLimitation] {
        let unilateral = isUnilateral ?? exercise.isUnilateral
        return limitations.filter { limitation in
            guard matches(exercise: exercise, displayName: displayName, limitation: limitation) else {
                return false
            }
            return appliesToLoggedSide(
                limitation: limitation,
                loggedSide: loggedSide,
                isUnilateral: unilateral
            )
        }
    }

    static func matchedSides(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> [LimitationSide] {
        matchingLimitations(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations,
            loggedSide: loggedSide,
            isUnilateral: isUnilateral
        ).map(\.side)
    }

    static func warns(
        exercise: Exercise,
        displayName: String? = nil,
        limitations: [TrainingLimitation],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> Bool {
        match(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations,
            loggedSide: loggedSide,
            isUnilateral: isUnilateral
        ) != .none
    }

    static func appliesToLoggedSide(
        limitation: TrainingLimitation,
        loggedSide: ExerciseSide?,
        isUnilateral: Bool
    ) -> Bool {
        guard isUnilateral, let loggedSide else { return true }
        return limitation.side.affects(loggedSide)
    }

    static func inferredPattern(for exercise: Exercise) -> MovementPattern? {
        if let pattern = exercise.movementPattern {
            return pattern
        }
        if let catalog = StrengthExerciseMetadataCatalog.byName[exercise.name]?.pattern {
            return catalog
        }
        let name = normalize(exercise.name)
        if containsKeyword(name, "squat") { return .squat }
        if containsKeyword(name, "deadlift")
            || containsKeyword(name, "rdl")
            || containsKeyword(name, "hinge")
            || containsKeyword(name, "good morning")
            || containsKeyword(name, "hip thrust") {
            return .hinge
        }
        if containsKeyword(name, "lunge")
            || containsKeyword(name, "split squat")
            || containsKeyword(name, "step up") {
            return .lunge
        }
        if containsKeyword(name, "overhead")
            || containsKeyword(name, "shoulder press")
            || containsKeyword(name, "military") {
            return .verticalPush
        }
        if containsKeyword(name, "bench")
            || containsKeyword(name, "chest press")
            || containsKeyword(name, "push up")
            || containsKeyword(name, "dip")
            || containsKeyword(name, "fly") {
            return .horizontalPush
        }
        if containsKeyword(name, "row") || containsKeyword(name, "face pull") {
            return .horizontalPull
        }
        if containsKeyword(name, "pull up")
            || containsKeyword(name, "pulldown")
            || containsKeyword(name, "chin") {
            return .verticalPull
        }
        if containsKeyword(name, "carry") || containsKeyword(name, "farmer") {
            return .carry
        }
        if containsKeyword(name, "plank")
            || containsKeyword(name, "crunch")
            || containsKeyword(name, "twist") {
            return .rotation
        }
        return nil
    }

    static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let replaced = folded
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
        return collapseWhitespace(replaced).lowercased()
    }

    static func matches(
        exercise: Exercise,
        displayName: String? = nil,
        limitation: TrainingLimitation
    ) -> Bool {
        guard limitation.status == .active else { return false }
        if limitation.allowedExerciseIDs.contains(exercise.id) {
            return false
        }

        let names = normalizedNames(exercise: exercise, displayName: displayName)
        if limitation.excludedExerciseIDs.contains(exercise.id) {
            return true
        }
        if names.contains(where: { limitation.excludedExerciseNames.contains($0) }) {
            return true
        }

        if limitation.region == .other {
            return false
        }

        if !limitation.movementPatterns.isEmpty {
            guard let pattern = inferredPattern(for: exercise),
                  limitation.movementPatterns.contains(pattern) else {
                return false
            }
        }

        return regionMatches(
            region: limitation.region,
            exercise: exercise,
            names: names
        )
    }

    // MARK: - Region rules

    private static func regionMatches(
        region: LimitationBodyRegion,
        exercise: Exercise,
        names: [String]
    ) -> Bool {
        let pattern = inferredPattern(for: exercise)
        let role = exercise.exerciseRole
        let muscles = Set(exercise.targetedMuscles)

        switch region {
        case .shoulder:
            if isTricepsIsolation(muscles: muscles, role: role),
               !isOverhead(pattern: pattern, names: names) {
                return false
            }
            if pattern == .verticalPush { return true }
            if pattern == .horizontalPush,
               role == .compound || !muscles.isDisjoint(with: chestOrFrontDelt) {
                return true
            }
            if !muscles.isDisjoint(with: deltOrCuff) { return true }
            return namesContainAny(names, shoulderKeywords)

        case .elbow:
            if !muscles.isDisjoint(with: elbowMuscles) { return true }
            if namesContainAny(names, elbowKeywords, excluding: elbowNegativeKeywords) {
                return true
            }
            return false

        case .wrist:
            if muscles.contains(.forearms) { return true }
            return namesContainAny(names, wristKeywords, excluding: wristNegativeKeywords)

        case .neck:
            if namesContainAny(names, neckKeywords) { return true }
            return muscles.contains(.traps) && role != .compound

        case .upperBack:
            if let pattern,
               (pattern == .horizontalPull || pattern == .verticalPull),
               role == .compound {
                return true
            }
            if !muscles.isDisjoint(with: upperBackMuscles) { return true }
            return namesContainAny(names, upperBackKeywords)

        case .lowerBack:
            if pattern == .hinge && role != .isolation && !isTrapShrug(muscles: muscles, names: names) {
                return true
            }
            if pattern == .squat,
               role == .compound,
               namesContainAny(names, lowerBackSquatKeywords) {
                return true
            }
            return namesContainAny(names, lowerBackKeywords)

        case .hip:
            if let pattern,
               (pattern == .hinge || pattern == .lunge),
               role != .isolation,
               !isTrapShrug(muscles: muscles, names: names) {
                return true
            }
            if !muscles.isDisjoint(with: hipMuscles) { return true }
            return namesContainAny(names, hipKeywords)

        case .knee:
            if isCalfIsolation(muscles: muscles, role: role, names: names) {
                return false
            }
            if pattern == .squat || pattern == .lunge { return true }
            if exercise.targetedMuscles.first == .quads { return true }
            return namesContainAny(names, kneeKeywords)

        case .ankle:
            if !muscles.isDisjoint(with: ankleMuscles) { return true }
            return namesContainAny(names, ankleKeywords)

        case .other:
            return false
        }
    }

    // MARK: - Keyword tables

    private static let chestOrFrontDelt: Set<MuscleGroup> = [
        .chest, .upperChest, .lowerChest, .frontDelts
    ]
    private static let deltOrCuff: Set<MuscleGroup> = [
        .frontDelts, .sideDelts, .rearDelts, .rotatorCuff
    ]
    private static let elbowMuscles: Set<MuscleGroup> = [.biceps, .triceps, .brachialis]
    private static let upperBackMuscles: Set<MuscleGroup> = [.upperBack, .midBack, .rhomboids]
    private static let hipMuscles: Set<MuscleGroup> = [.hipFlexors, .adductors, .abductors]
    private static let ankleMuscles: Set<MuscleGroup> = [.calves, .soleus]

    private static let shoulderKeywords = [
        "overhead", "shoulder press", "military", "arnold", "push press",
        "upright row", "dip", "dips", "bench dip", "pullover", "snatch",
        "jerk", "handstand", "lateral raise", "front raise"
    ]
    private static let elbowKeywords = [
        "curl", "pushdown", "skull", "kickback", "extension", "dip", "dips",
        "jm press", "close grip", "chin up"
    ]
    private static let elbowNegativeKeywords = [
        "leg extension", "back extension", "leg curl", "hamstring curl", "nordic hamstring"
    ]
    private static let wristNegativeKeywords = ["leg curl", "hamstring curl", "nordic hamstring"]
    private static let wristKeywords = [
        "wrist", "curl", "reverse curl", "farmer", "carry", "suitcase",
        "front squat", "zercher", "clean", "snatch", "push up", "pushup", "plank"
    ]
    private static let neckKeywords = ["shrug", "upright row", "neck"]
    private static let upperBackKeywords = ["row", "pull up", "pullup", "pulldown", "chin up"]
    private static let lowerBackSquatKeywords = ["barbell", "smith", "safety bar", "zercher", "box"]
    private static let lowerBackKeywords = [
        "bent over", "good morning", "back extension", "hyperextension", "deadlift"
    ]
    private static let hipKeywords = [
        "squat", "lunge", "split squat", "step up", "hip thrust", "glute bridge", "swing"
    ]
    private static let kneeKeywords = [
        "squat", "lunge", "leg press", "leg extension", "step up", "split squat",
        "hack", "sissy", "pistol", "jump", "nordic"
    ]
    private static let ankleKeywords = ["calf", "jump", "skipping", "sprint", "box jump"]

    // MARK: - Helpers

    private static func normalizedNames(exercise: Exercise, displayName: String?) -> [String] {
        var names = [normalize(exercise.name)]
        if let displayName {
            let normalized = normalize(displayName)
            if !normalized.isEmpty, !names.contains(normalized) {
                names.append(normalized)
            }
        }
        return names
    }

    private static func isTricepsIsolation(muscles: Set<MuscleGroup>, role: ExerciseRole) -> Bool {
        guard role == .isolation, !muscles.isEmpty else { return false }
        return muscles.isSubset(of: [.triceps])
    }

    private static func isOverhead(pattern: MovementPattern?, names: [String]) -> Bool {
        pattern == .verticalPush || namesContainAny(names, ["overhead"])
    }

    private static func isTrapShrug(muscles: Set<MuscleGroup>, names: [String]) -> Bool {
        namesContainAny(names, ["shrug"]) && (muscles.isEmpty || muscles.isSubset(of: [.traps]))
    }

    private static func isCalfIsolation(
        muscles: Set<MuscleGroup>,
        role: ExerciseRole,
        names: [String]
    ) -> Bool {
        guard role == .isolation else { return false }
        let calfOnly = !muscles.isEmpty && muscles.isSubset(of: ankleMuscles)
        return calfOnly || namesContainAny(names, ["calf"])
    }

    private static func namesContainAny(
        _ names: [String],
        _ keywords: [String],
        excluding negatives: [String] = []
    ) -> Bool {
        for name in names {
            if negatives.contains(where: { containsKeyword(name, $0) }) {
                let remaining = keywords.filter { keyword in
                    let blockedByNegative = negatives.contains { negative in
                        containsKeyword(negative, keyword)
                    }
                    return !blockedByNegative && keyword != "extension" && keyword != "curl"
                }
                if remaining.contains(where: { containsKeyword(name, $0) }) {
                    return true
                }
                continue
            }
            if keywords.contains(where: { containsKeyword(name, $0) }) {
                return true
            }
        }
        return false
    }

    static func containsKeyword(_ haystack: String, _ keyword: String) -> Bool {
        let needle = normalize(keyword)
        guard !needle.isEmpty, !haystack.isEmpty else { return false }
        let paddedHaystack = " \(haystack) "
        if paddedHaystack.contains(" \(needle) ") {
            return true
        }
        // Whole-word plurals: "lunges" matches "lunge", "curls" matches "curl".
        if !needle.contains(" ") {
            if paddedHaystack.contains(" \(needle)s ") { return true }
            if paddedHaystack.contains(" \(needle)es ") { return true }
        } else if paddedHaystack.contains(" \(needle)s ") {
            return true
        }
        return false
    }

    private static func collapseWhitespace(_ text: String) -> String {
        text.split { $0.isWhitespace || $0.isNewline }.joined(separator: " ")
    }

    private static func sortedUniqueRegions(_ regions: [LimitationBodyRegion]) -> [LimitationBodyRegion] {
        let unique = Set(regions)
        return LimitationBodyRegion.allCases.filter { unique.contains($0) }
    }
}
