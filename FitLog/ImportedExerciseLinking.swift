//
//  ImportedExerciseLinking.swift
//  FitLog
//
//  Maps Hevy / Strong exercise titles onto the on-device library.
//  Matching is exact (via ExerciseNameResolution.normalizationKey), then an alias
//  table, then an equipment-suffix reorder. Unknown names stay custom.
//

import Foundation

enum ImportedExerciseLinking {
    /// Library exercise when the imported title matches, otherwise a custom display name.
    static func resolve(importedName: String, library: [Exercise]) -> ExerciseNameResolutionResult? {
        let trimmed = importedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let byKey = libraryByNormalizedName(library)
        let candidateKeys = candidateNormalizedKeys(for: trimmed)

        for key in candidateKeys {
            if let match = byKey[key] {
                return .linked(match)
            }
            if let canonical = aliasTargets[key],
               let match = byKey[ExerciseNameResolution.normalizationKey(canonical)] {
                return .linked(match)
            }
        }

        for tokens in candidateTokenSets(for: trimmed) {
            let matches = library.filter { Set(tokenList($0.name)) == tokens }
            if matches.count == 1, let only = matches.first {
                return .linked(only)
            }
        }

        if let base = baseNameStrippingEquipment(trimmed) {
            let baseTokens = Set(tokenList(base))
            if !baseTokens.isEmpty {
                let matches = library.filter { Set(tokenList($0.name)) == baseTokens }
                if matches.count == 1, let only = matches.first {
                    return .linked(only)
                }
            }
        }

        return .createCustom(displayName: trimmed)
    }

    // MARK: - Aliases

    /// Normalized imported titles (including equipment-prefix reorderings) → library exercise name.
    private static let aliasTargets: [String: String] = {
        let pairs: [(String, String)] = [
            ("squat (barbell)", "Back Squat (High Bar)"),
            ("barbell squat", "Back Squat (High Bar)"),
            ("back squat", "Back Squat (High Bar)"),
            ("deadlift (barbell)", "Deadlift (Conventional)"),
            ("barbell deadlift", "Deadlift (Conventional)"),
            ("conventional deadlift", "Deadlift (Conventional)"),
            ("romanian deadlift (barbell)", "Romanian Deadlift"),
            ("barbell romanian deadlift", "Romanian Deadlift"),
            ("overhead press (barbell)", "Overhead Barbell Press"),
            ("barbell overhead press", "Overhead Barbell Press"),
            ("bent over row (barbell)", "Bent-Over Barbell Row"),
            ("barbell bent over row", "Bent-Over Barbell Row"),
            ("lat pulldown (cable)", "Lat Pulldown (Wide Grip)"),
            ("cable lat pulldown", "Lat Pulldown (Wide Grip)"),
            ("seated row (cable)", "Seated Cable Row"),
            ("cable seated row", "Seated Cable Row"),
            ("bicep curl (barbell)", "Barbell Bicep Curl"),
            ("barbell bicep curl", "Barbell Bicep Curl"),
            ("hammer curl (dumbbell)", "Dumbbell Hammer Curl"),
            ("dumbbell hammer curl", "Dumbbell Hammer Curl"),
            ("lateral raise (dumbbell)", "Lateral Raise"),
            ("dumbbell lateral raise", "Lateral Raise"),
            ("leg press (machine)", "Leg Press"),
            ("machine leg press", "Leg Press"),
            ("leg extension (machine)", "Leg Extension"),
            ("machine leg extension", "Leg Extension"),
            ("face pull (cable)", "Face Pull"),
            ("cable face pull", "Face Pull"),
            ("tricep pushdown (cable)", "Tricep Pushdown"),
            ("cable tricep pushdown", "Tricep Pushdown"),
            ("pull up", "Pull-Up"),
            ("pull-up", "Pull-Up"),
            ("chin up", "Chin-Up"),
            ("chin-up", "Chin-Up"),
        ]
        var map: [String: String] = [:]
        for (key, value) in pairs {
            map[ExerciseNameResolution.normalizationKey(key)] = value
        }
        return map
    }()

    // MARK: - Name candidates

    private static func candidateNormalizedKeys(for name: String) -> [String] {
        var keys: [String] = []
        func append(_ raw: String) {
            let key = ExerciseNameResolution.normalizationKey(raw)
            if !key.isEmpty, !keys.contains(key) {
                keys.append(key)
            }
        }
        append(name)
        guard let (base, equipment) = splitEquipmentSuffix(name) else { return keys }
        append("\(equipment) \(base)")
        let parts = base.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        if parts.count >= 2 {
            var inserted = parts
            inserted.insert(equipment, at: 1)
            append(inserted.joined(separator: " "))
        }
        return keys
    }

    private static func candidateTokenSets(for name: String) -> [Set<String>] {
        var sets: [Set<String>] = []
        func append(_ raw: String) {
            let tokens = Set(tokenList(raw))
            if !tokens.isEmpty, !sets.contains(tokens) {
                sets.append(tokens)
            }
        }
        append(name)
        if let (base, equipment) = splitEquipmentSuffix(name) {
            append("\(equipment) \(base)")
        }
        return sets
    }

    private static func baseNameStrippingEquipment(_ name: String) -> String? {
        guard let (base, _) = splitEquipmentSuffix(name) else { return nil }
        return base
    }

    /// `"Bench Press (Barbell)"` → `("Bench Press", "Barbell")`. Grip/variation parentheses are left alone.
    private static func splitEquipmentSuffix(_ name: String) -> (base: String, equipment: String)? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix(")"), let open = trimmed.lastIndex(of: "(") else { return nil }
        let base = trimmed[..<open].trimmingCharacters(in: .whitespacesAndNewlines)
        let insideStart = trimmed.index(after: open)
        let insideEnd = trimmed.index(before: trimmed.endIndex)
        guard insideStart <= insideEnd else { return nil }
        let equipmentRaw = trimmed[insideStart..<insideEnd].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, !equipmentRaw.isEmpty else { return nil }
        guard let display = equipmentDisplay(from: equipmentRaw) else { return nil }
        return (base, display)
    }

    private static func equipmentDisplay(from raw: String) -> String? {
        let parts = tokenList(raw)
        guard !parts.isEmpty, isEquipmentPhrase(parts) else { return nil }
        if parts.contains("dumbbell") { return "Dumbbell" }
        if parts.contains("barbell") { return "Barbell" }
        if parts.contains("cable") { return "Cable" }
        if parts.contains("kettlebell") { return "Kettlebell" }
        if parts.contains("machine") { return "Machine" }
        if parts.contains("smith") { return "Smith" }
        if parts.contains("band") { return "Band" }
        if parts.contains("ez") { return "EZ-Bar" }
        if parts.contains("bodyweight") { return "Bodyweight" }
        return raw
    }

    private static func isEquipmentPhrase(_ parts: [String]) -> Bool {
        let known: Set<String> = [
            "barbell", "dumbbell", "cable", "machine", "kettlebell", "smith",
            "band", "ez", "trap", "bodyweight", "bar", "bars"
        ]
        return parts.allSatisfy { known.contains($0) }
    }

    private static func libraryByNormalizedName(_ library: [Exercise]) -> [String: Exercise] {
        var map: [String: Exercise] = [:]
        for exercise in library {
            let key = ExerciseNameResolution.normalizationKey(exercise.name)
            if map[key] == nil {
                map[key] = exercise
            }
        }
        return map
    }

    private static func tokenList(_ name: String) -> [String] {
        let folded = name.lowercased()
        let cleaned = folded.replacingOccurrences(
            of: "[^a-z0-9]+",
            with: " ",
            options: .regularExpression
        )
        return cleaned.split(separator: " ").map { token -> String in
            let word = String(token)
            return word == "dumbell" ? "dumbbell" : word
        }
    }
}
