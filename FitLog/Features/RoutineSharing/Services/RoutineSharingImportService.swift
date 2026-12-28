//
//  RoutineSharingImportService.swift
//  FitLog
//
//  Parse, preview, map, and flag limitations. Never writes library data.
//

import Foundation

enum RoutineSharingImportService {
    static func preview(
        json data: Data,
        library: [Exercise],
        remapStore: (any CSVExerciseRemapStoring)?,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        limitations: [TrainingLimitation] = [],
        existingWorkoutNames: [String] = [],
        existingProgramName: String? = nil
    ) throws -> RoutineSharingPreview {
        let document = try RoutineSharingCodec.decode(data)
        return preview(
            document: document,
            library: library,
            remapStore: remapStore,
            mappingOverrides: mappingOverrides,
            limitations: limitations,
            existingWorkoutNames: existingWorkoutNames,
            existingProgramName: existingProgramName
        )
    }

    static func preview(
        shareURL url: URL,
        library: [Exercise],
        remapStore: (any CSVExerciseRemapStoring)?,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        limitations: [TrainingLimitation] = [],
        existingWorkoutNames: [String] = [],
        existingProgramName: String? = nil
    ) throws -> RoutineSharingPreview {
        let document = try RoutineShareLinkCodec.document(from: url)
        return preview(
            document: document,
            library: library,
            remapStore: remapStore,
            mappingOverrides: mappingOverrides,
            limitations: limitations,
            existingWorkoutNames: existingWorkoutNames,
            existingProgramName: existingProgramName
        )
    }

    static func preview(
        document: RoutineSharingDocument,
        library: [Exercise],
        remapStore: (any CSVExerciseRemapStoring)?,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        limitations: [TrainingLimitation] = [],
        existingWorkoutNames: [String] = [],
        existingProgramName: String? = nil
    ) -> RoutineSharingPreview {
        let names = uniqueExerciseNames(in: document)
        let mappingRows = CSVExerciseMappingService.classify(
            importedNames: names,
            library: library,
            remapStore: remapStore,
            overrides: mappingOverrides
        )
        let flags = limitationFlags(
            mappingRows: mappingRows,
            library: library,
            limitations: limitations
        )
        let importedDayNames = Set(
            document.weeks.flatMap(\.days).map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let collidingWorkouts = existingWorkoutNames.filter {
            importedDayNames.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                || $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    == document.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let collidingProgram: String?
        if document.kind == .program,
           let existingProgramName,
           existingProgramName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == document.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            collidingProgram = existingProgramName
        } else {
            collidingProgram = nil
        }
        return RoutineSharingPreview(
            document: document,
            mappingRows: mappingRows,
            limitationFlags: flags,
            collidingWorkoutNames: collidingWorkouts,
            collidingProgramName: collidingProgram
        )
    }

    static func uniqueExerciseNames(in document: RoutineSharingDocument) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for name in document.allExerciseNames {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = ExerciseNameResolution.normalizationKey(trimmed)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            names.append(trimmed)
        }
        return names
    }

    static func limitationFlags(
        mappingRows: [CSVExerciseMappingRow],
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> [RoutineSharingLimitationFlag] {
        let active = limitations.filter { $0.status == .active }
        guard !active.isEmpty else { return [] }
        var flags: [RoutineSharingLimitationFlag] = []
        for row in mappingRows {
            let exercise = resolvedExercise(for: row, library: library)
            let match = LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: row.resolvedDisplayName,
                limitations: active
            )
            switch match {
            case .none:
                continue
            case .avoid(let regions):
                flags.append(
                    RoutineSharingLimitationFlag(
                        exerciseName: row.resolvedDisplayName,
                        exerciseNameKey: row.importedNameKey,
                        mode: "avoid",
                        regions: regions.map(\.rawValue),
                        summary: "Conflicts with an active limitation: avoid \(regions.map(\.displayTitle).joined(separator: ", "))"
                    )
                )
            case .modifyCapLoad(let regions):
                flags.append(
                    RoutineSharingLimitationFlag(
                        exerciseName: row.resolvedDisplayName,
                        exerciseNameKey: row.importedNameKey,
                        mode: "modify",
                        regions: regions.map(\.rawValue),
                        summary: "Conflicts with an active limitation: modify / cap load for \(regions.map(\.displayTitle).joined(separator: ", "))"
                    )
                )
            }
        }
        return flags
    }

    static func resolvedExercise(for row: CSVExerciseMappingRow, library: [Exercise]) -> Exercise {
        switch row.decision {
        case .link(let exerciseID, let displayName):
            if let match = library.first(where: { $0.id == exerciseID }) {
                return match
            }
            return Exercise(id: exerciseID, name: displayName, description: "", targetedMuscles: [.other])
        case .createCustom(let displayName):
            return Exercise(
                id: UUID(),
                name: displayName,
                description: "",
                targetedMuscles: [.other],
                isCustom: true
            )
        }
    }
}
