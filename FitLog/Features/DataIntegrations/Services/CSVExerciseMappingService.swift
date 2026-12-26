//
//  CSVExerciseMappingService.swift
//  FitLog
//
//  Classifies imported CSV exercise names as Matched / Suggested / Unmatched
//  and resolves the in-memory decision used before Import writes anything.
//

import Foundation

enum CSVExerciseMappingService {
    static func uniqueImportedNames(from rows: [ImportedSetRow]) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for row in rows {
            let trimmed = row.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = ExerciseNameResolution.normalizationKey(trimmed)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            names.append(trimmed)
        }
        return names
    }

    static func uniqueImportedNames(fromSessions sessions: [WorkoutSession]) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for session in sessions {
            for log in session.exerciseLogs {
                let trimmed = (log.workoutExercise.snapshot?.nameAtTimeOfLog ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let key = ExerciseNameResolution.normalizationKey(trimmed)
                guard !key.isEmpty, !seen.contains(key) else { continue }
                seen.insert(key)
                names.append(trimmed)
            }
        }
        return names
    }

    static func classify(
        importedNames: [String],
        library: [Exercise],
        remapStore: (any CSVExerciseRemapStoring)? = nil,
        overrides: [CSVExerciseMappingOverride] = []
    ) -> [CSVExerciseMappingRow] {
        let overrideByKey = overrideMap(overrides)
        return importedNames.map { importedName in
            classifyOne(
                importedName: importedName,
                library: library,
                remapStore: remapStore,
                override: overrideByKey[ExerciseNameResolution.normalizationKey(importedName)]
            )
        }
    }

    static func decisionsByKey(from rows: [CSVExerciseMappingRow]) -> [String: CSVExerciseMappingDecision] {
        var map: [String: CSVExerciseMappingDecision] = [:]
        for row in rows {
            map[row.importedNameKey] = row.decision
        }
        return map
    }

    static func recordsToPersist(
        from rows: [CSVExerciseMappingRow],
        library: [Exercise] = []
    ) -> [CSVExerciseRemapRecord] {
        rows.map { row in
            switch row.decision {
            case .link(let exerciseID, let displayName):
                let linked = library.first { $0.id == exerciseID }
                if linked?.isCustom == true {
                    return CSVExerciseRemapRecord(
                        importedNameKey: row.importedNameKey,
                        importedDisplayName: row.importedName,
                        kind: .custom,
                        libraryExerciseID: nil,
                        libraryExerciseName: nil,
                        customDisplayName: displayName
                    )
                }
                return CSVExerciseRemapRecord(
                    importedNameKey: row.importedNameKey,
                    importedDisplayName: row.importedName,
                    kind: .library,
                    libraryExerciseID: exerciseID,
                    libraryExerciseName: displayName,
                    customDisplayName: nil
                )
            case .createCustom(let displayName):
                return CSVExerciseRemapRecord(
                    importedNameKey: row.importedNameKey,
                    importedDisplayName: row.importedName,
                    kind: .custom,
                    libraryExerciseID: nil,
                    libraryExerciseName: nil,
                    customDisplayName: displayName
                )
            }
        }
    }

    static func persistConfirmedMappings(
        from rows: [CSVExerciseMappingRow],
        store: any CSVExerciseRemapStoring,
        library: [Exercise] = []
    ) {
        store.save(recordsToPersist(from: rows, library: library))
    }

    /// Library exercise for a saved remap, preferring the stored id then the stored name.
    static func resolvedLibraryExercise(
        for record: CSVExerciseRemapRecord,
        library: [Exercise]
    ) -> Exercise? {
        guard record.kind == .library else { return nil }
        if let id = record.libraryExerciseID, let match = library.first(where: { $0.id == id }) {
            return match
        }
        if let name = record.libraryExerciseName {
            let key = ExerciseNameResolution.normalizationKey(name)
            return library.first { ExerciseNameResolution.normalizationKey($0.name) == key }
        }
        return nil
    }

    // MARK: - Classification

    private static func classifyOne(
        importedName: String,
        library: [Exercise],
        remapStore: (any CSVExerciseRemapStoring)?,
        override: CSVExerciseMappingDecision?
    ) -> CSVExerciseMappingRow {
        let trimmed = importedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = ExerciseNameResolution.normalizationKey(trimmed)
        let exact = exactLibraryMatch(for: trimmed, library: library)
        let suggestion = suggestedLibraryMatch(for: trimmed, library: library, exact: exact)

        if let override {
            let resolved = resolvedOverride(override, library: library) ?? defaultDecision(
                importedName: trimmed,
                library: library,
                exact: exact
            )
            return CSVExerciseMappingRow(
                importedName: trimmed,
                importedNameKey: key,
                group: group(exact: exact, suggestion: suggestion, remembered: false),
                suggestedExerciseID: suggestion?.id,
                suggestedExerciseName: suggestion?.name,
                decision: resolved,
                isRemembered: false,
                isUserOverride: true
            )
        }

        if let store = remapStore, let record = store.record(forImportedName: trimmed) {
            if record.kind == .custom, let decision = record.decision {
                let reused = reusedCustomDecision(decision, library: library)
                return CSVExerciseMappingRow(
                    importedName: trimmed,
                    importedNameKey: key,
                    group: .matched,
                    suggestedExerciseID: suggestion?.id,
                    suggestedExerciseName: suggestion?.name,
                    decision: reused,
                    isRemembered: true,
                    isUserOverride: false
                )
            }
            if let exercise = resolvedLibraryExercise(for: record, library: library) {
                return CSVExerciseMappingRow(
                    importedName: trimmed,
                    importedNameKey: key,
                    group: .matched,
                    suggestedExerciseID: suggestion?.id ?? exercise.id,
                    suggestedExerciseName: suggestion?.name ?? exercise.name,
                    decision: .link(exerciseID: exercise.id, displayName: exercise.name),
                    isRemembered: true,
                    isUserOverride: false
                )
            }
        }

        let remembered = false
        return CSVExerciseMappingRow(
            importedName: trimmed,
            importedNameKey: key,
            group: group(exact: exact, suggestion: suggestion, remembered: remembered),
            suggestedExerciseID: suggestion?.id,
            suggestedExerciseName: suggestion?.name,
            decision: defaultDecision(importedName: trimmed, library: library, exact: exact),
            isRemembered: remembered,
            isUserOverride: false
        )
    }

    private static func group(
        exact: Exercise?,
        suggestion: Exercise?,
        remembered: Bool
    ) -> CSVExerciseMatchGroup {
        if remembered || exact != nil { return .matched }
        if suggestion != nil { return .suggested }
        return .unmatched
    }

    /// Keeps the current importer default: exact and alias/normalized library
    /// links apply automatically. Fuzzy-only candidates stay Suggested until Accept.
    private static func defaultDecision(
        importedName: String,
        library: [Exercise],
        exact: Exercise?
    ) -> CSVExerciseMappingDecision {
        if let exact {
            return .link(exerciseID: exact.id, displayName: exact.name)
        }
        if case .linked(let exercise) = ImportedExerciseLinking.resolve(importedName: importedName, library: library) {
            return .link(exerciseID: exercise.id, displayName: exercise.name)
        }
        return .createCustom(displayName: importedName)
    }

    private static func resolvedOverride(
        _ override: CSVExerciseMappingDecision,
        library: [Exercise]
    ) -> CSVExerciseMappingDecision? {
        switch override {
        case .createCustom(let displayName):
            let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return reusedCustomDecision(.createCustom(displayName: trimmed), library: library)
        case .link(let exerciseID, let displayName):
            if let match = library.first(where: { $0.id == exerciseID }) {
                return .link(exerciseID: match.id, displayName: match.name)
            }
            let key = ExerciseNameResolution.normalizationKey(displayName)
            if let match = library.first(where: { ExerciseNameResolution.normalizationKey($0.name) == key }) {
                return .link(exerciseID: match.id, displayName: match.name)
            }
            return nil
        }
    }

    /// Reuse an existing library row when a remembered or chosen custom name already exists.
    static func reusedCustomDecision(
        _ decision: CSVExerciseMappingDecision,
        library: [Exercise]
    ) -> CSVExerciseMappingDecision {
        guard case .createCustom(let displayName) = decision else { return decision }
        if let existing = exactLibraryMatch(for: displayName, library: library) {
            return .link(exerciseID: existing.id, displayName: existing.name)
        }
        return decision
    }

    private static func exactLibraryMatch(for importedName: String, library: [Exercise]) -> Exercise? {
        let key = ExerciseNameResolution.normalizationKey(importedName)
        return library.first { ExerciseNameResolution.normalizationKey($0.name) == key }
    }

    /// Alias, equipment-reorder, token-set, then fuzzy library candidates.
    private static func suggestedLibraryMatch(
        for importedName: String,
        library: [Exercise],
        exact: Exercise?
    ) -> Exercise? {
        if exact != nil { return nil }
        if case .linked(let exercise) = ImportedExerciseLinking.resolve(importedName: importedName, library: library) {
            return exercise
        }
        if case .linked(let exercise) = ExerciseNameResolution.resolve(planName: importedName, library: library) {
            return exercise
        }
        return nil
    }

    private static func overrideMap(
        _ overrides: [CSVExerciseMappingOverride]
    ) -> [String: CSVExerciseMappingDecision] {
        var map: [String: CSVExerciseMappingDecision] = [:]
        for override in overrides {
            let key = ExerciseNameResolution.normalizationKey(override.importedName)
            guard !key.isEmpty else { continue }
            map[key] = override.decision
        }
        return map
    }
}
