//
//  ExerciseEquipmentFilter.swift
//  FitLog
//
//  Equipment chips for exercise pickers. Matches current library names/descriptions
//  and a future `equipment` field without changing the Exercise model.
//

import Foundation

enum ExerciseEquipmentChip: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case barbell = "Barbell"
    case dumbbell = "Dumbbell"
    case cable = "Cable"
    case machine = "Machine"
    case kettlebell = "Kettlebell"
    case bodyweight = "Bodyweight"

    var id: String { rawValue }

    var accessibilityIdentifier: String {
        "fitlog.exercise.equipment.\(rawValue.lowercased())"
    }
}

enum ExerciseEquipmentFilter {
    /// Built-in library names whose equipment is not obvious from a single keyword.
    /// Keys are stored as written, then normalized so hyphens and parentheses still match.
    private static let catalog: [String: Set<ExerciseEquipmentChip>] = {
        let raw: [String: Set<ExerciseEquipmentChip>] = [
        "barbell bench press": [.barbell],
        "incline barbell bench press": [.barbell],
        "decline barbell bench press": [.barbell],
        "dumbbell bench press": [.dumbbell],
        "incline dumbbell press": [.dumbbell],
        "dumbbell flies": [.dumbbell],
        "cable crossover": [.cable],
        "overhead barbell press": [.barbell],
        "seated dumbbell press": [.dumbbell],
        "arnold press": [.dumbbell],
        "lateral raise": [.dumbbell],
        "front raise": [.dumbbell],
        "rear delt fly": [.dumbbell, .machine],
        "tricep pushdown": [.cable],
        "overhead tricep extension": [.cable, .dumbbell],
        "skull crushers": [.barbell],
        "close-grip bench press": [.barbell],
        "dips (chest/triceps)": [.bodyweight],
        "pull-up": [.bodyweight],
        "chin-up": [.bodyweight],
        "lat pulldown (wide grip)": [.cable],
        "lat pulldown (neutral grip)": [.cable],
        "bent-over barbell row": [.barbell],
        "pendlay row": [.barbell],
        "seated cable row": [.cable],
        "single-arm dumbbell row": [.dumbbell],
        "t-bar row": [.barbell],
        "face pull": [.cable],
        "deadlift (conventional)": [.barbell],
        "romanian deadlift": [.barbell],
        "barbell shrug": [.barbell],
        "back squat (high bar)": [.barbell],
        "low-bar back squat": [.barbell],
        "front squat": [.barbell],
        "leg press": [.machine],
        "hack squat": [.machine],
        "bulgarian split squat": [.dumbbell, .bodyweight],
        "walking lunges": [.dumbbell],
        "leg extension": [.machine],
        "lying leg curl": [.machine],
        "seated leg curl": [.machine],
        "standing calf raise": [.machine],
        "seated calf raise": [.machine],
        "barbell bicep curl": [.barbell],
        "ez-bar curl": [.barbell],
        "dumbbell hammer curl": [.dumbbell],
        "concentration curl": [.dumbbell],
        "cable bicep curl": [.cable],
        "plank": [.bodyweight],
        "hanging leg raise": [.bodyweight],
        "ab wheel rollout": [.bodyweight],
        "russian twist": [.bodyweight, .dumbbell],
        "cable crunch": [.cable],
        ]
        var normalized: [String: Set<ExerciseEquipmentChip>] = [:]
        for (name, chips) in raw {
            normalized[normalize(name), default: []].formUnion(chips)
        }
        return normalized
    }()

    static func matches(
        _ exercise: Exercise,
        chip: ExerciseEquipmentChip
    ) -> Bool {
        guard chip != .all else { return true }
        return resolvedChips(for: exercise).contains(chip)
    }

    /// AND composition with search text and an optional muscle-group filter.
    static func matches(
        _ exercise: Exercise,
        chip: ExerciseEquipmentChip,
        searchQuery: String,
        resolvedDisplayName: String,
        muscleGroup: MuscleGroup? = nil
    ) -> Bool {
        if let muscleGroup, !exercise.targetedMuscles.contains(muscleGroup) {
            return false
        }
        if !exercise.matchesExerciseSearch(query: searchQuery, resolvedDisplayName: resolvedDisplayName) {
            return false
        }
        return matches(exercise, chip: chip)
    }

    static func resolvedChips(for exercise: Exercise) -> Set<ExerciseEquipmentChip> {
        var chips = Set<ExerciseEquipmentChip>()

        if let mirrored = mirroredEquipmentString(from: exercise) {
            chips.formUnion(chipsMatching(normalized: normalize(mirrored)))
        }

        if let cardio = exercise.cardioMetadata?.equipment {
            chips.formUnion(chipsMatching(cardio: cardio))
        }

        let nameKey = normalize(exercise.name)
        if let cataloged = catalog[nameKey] {
            chips.formUnion(cataloged)
        }

        let haystack = normalize("\(exercise.name) \(exercise.description)")
        chips.formUnion(chipsMatching(normalized: haystack))

        if chips.isEmpty, looksLikeBodyweight(haystack) {
            chips.insert(.bodyweight)
        }
        return chips
    }

    static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        return String(scalars)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .lowercased()
    }

    private static func chipsMatching(cardio: CardioEquipment) -> Set<ExerciseEquipmentChip> {
        switch cardio {
        case .machine, .treadmill, .bike, .rower:
            return [.machine]
        case .none:
            return [.bodyweight]
        case .outdoor, .pool:
            return []
        }
    }

    private static func chipsMatching(normalized haystack: String) -> Set<ExerciseEquipmentChip> {
        var chips = Set<ExerciseEquipmentChip>()
        let tokens = Set(haystack.split(separator: " ").map(String.init))

        if tokens.contains("kettlebell") || tokens.contains("kettlebells") || tokens.contains("kb") {
            chips.insert(.kettlebell)
        }
        if tokens.contains("barbell") || tokens.contains("ezbar") || haystack.contains("ez bar")
            || tokens.contains("landmine") {
            chips.insert(.barbell)
        }
        if tokens.contains("dumbbell") || tokens.contains("dumbbells") || tokens.contains("db") {
            chips.insert(.dumbbell)
        }
        if tokens.contains("cable") || tokens.contains("cables") {
            chips.insert(.cable)
        }
        if tokens.contains("machine") || tokens.contains("smith") || haystack.contains("leg press")
            || haystack.contains("hack squat") || haystack.contains("pec deck")
            || haystack.contains("smith machine") {
            chips.insert(.machine)
        }
        if looksLikeBodyweight(haystack) {
            chips.insert(.bodyweight)
        }
        return chips
    }

    private static func looksLikeBodyweight(_ haystack: String) -> Bool {
        let tokens = Set(haystack.split(separator: " ").map(String.init))
        if tokens.contains("bodyweight") || haystack.contains("body weight") {
            return true
        }
        let names = [
            "pull up", "pullup", "chin up", "chinup", "push up", "pushup",
            "dip", "dips", "plank", "muscle up", "inverted row",
        ]
        return names.contains { haystack.contains($0) }
    }

    /// Reads a future `equipment` stored property if the model gains one.
    private static func mirroredEquipmentString(from exercise: Exercise) -> String? {
        let mirror = Mirror(reflecting: exercise)
        guard let value = mirror.children.first(where: { $0.label == "equipment" })?.value else {
            return nil
        }
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let raw = value as? any RawRepresentable, let string = raw.rawValue as? String {
            return string
        }
        let described = String(describing: value)
        if described == "nil" || described.hasPrefix("Optional(") && described == "Optional(nil)" {
            return nil
        }
        if described.hasPrefix("Optional("), described.hasSuffix(")") {
            let inner = String(described.dropFirst("Optional(".count).dropLast())
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            return inner.isEmpty || inner == "nil" ? nil : inner
        }
        return described
    }
}
