//
//  RoutineSharingExportService.swift
//  FitLog
//
//  Builds schemaVersion 1 documents from library workouts and programs.
//

import Foundation

enum RoutineSharingExportService {
    static let weightConfigKey = "Weight"
    static let weightUnitConfigKey = "Weight unit"
    static let legacyWeightConfigKey = "carbideTargetWeight"
    static let legacyWeightUnitConfigKey = "carbideTargetWeightUnit"

    /// Imported loads live in `Weight` / `Weight unit` (or the legacy carbide keys).
    /// A custom setup field with those names stays visible unless the row is an imported target.
    static func isImportedTargetField(_ name: String, in row: WorkoutExercise) -> Bool {
        guard isImportedWeightTarget(from: row) else { return false }
        return name == weightConfigKey
            || name == weightUnitConfigKey
            || name == legacyWeightConfigKey
            || name == legacyWeightUnitConfigKey
    }

    static func exportRoutine(
        _ workout: Workout,
        library: [Exercise],
        sidecar: (any RoutineSupersetSidecarStoring)? = nil,
        exportedAt: Date = Date()
    ) -> RoutineSharingDocument {
        let assignments = sidecar?.assignments(forWorkoutID: workout.id) ?? []
        let day = RoutineSharingDay(
            name: workout.name,
            exercises: workout.exercises.enumerated().map { index, row in
                exportExercise(row, index: index, library: library, assignments: assignments)
            }
        )
        return RoutineSharingDocument(
            schemaVersion: RoutineSharingDocument.currentSchemaVersion,
            kind: .routine,
            name: workout.name,
            exportedAt: iso8601(exportedAt),
            sessionsPerWeek: 1,
            weeks: [
                RoutineSharingWeek(weekIndex: 1, name: "Week 1", days: [day])
            ]
        )
    }

    static func exportProgram(
        name: String,
        sessionsPerWeek: Int,
        workoutsInCycle: [Workout],
        library: [Exercise],
        sidecar: (any RoutineSupersetSidecarStoring)? = nil,
        exportedAt: Date = Date()
    ) -> RoutineSharingDocument {
        let days = workoutsInCycle.map { workout in
            let assignments = sidecar?.assignments(forWorkoutID: workout.id) ?? []
            return RoutineSharingDay(
                name: workout.name,
                exercises: workout.exercises.enumerated().map { index, row in
                    exportExercise(row, index: index, library: library, assignments: assignments)
                }
            )
        }
        return RoutineSharingDocument(
            schemaVersion: RoutineSharingDocument.currentSchemaVersion,
            kind: .program,
            name: name,
            exportedAt: iso8601(exportedAt),
            sessionsPerWeek: min(max(1, sessionsPerWeek), 7),
            weeks: [
                RoutineSharingWeek(weekIndex: 1, name: "Week 1", days: days)
            ]
        )
    }

    static func exportDynamicProgram(
        _ program: DynamicProgram,
        workoutsByTemplateID: [UUID: Workout],
        library: [Exercise],
        sidecar: (any RoutineSupersetSidecarStoring)? = nil,
        exportedAt: Date = Date()
    ) -> RoutineSharingDocument {
        var weeks: [RoutineSharingWeek] = []
        var weekIndex = 1
        for block in program.blocks {
            let duration = max(1, block.durationWeeks)
            for _ in 0..<duration {
                let days: [RoutineSharingDay] = block.weeklyTemplates.map { template in
                    if let workout = workoutsByTemplateID[template.id] {
                        let assignments = sidecar?.assignments(forWorkoutID: workout.id) ?? []
                        let slotGroupingLabels = Self.groupingLabels(for: template.slots)
                        return RoutineSharingDay(
                            name: template.dayName.isEmpty ? workout.name : template.dayName,
                            exercises: workout.exercises.enumerated().map { index, row in
                                var exported = exportExercise(
                                    row,
                                    index: index,
                                    library: library,
                                    assignments: assignments
                                )
                                if exported.supersetGroup == nil,
                                   let slot = template.slots[safe: index],
                                   let labeled = slotGroupingLabels[slot.id] {
                                    exported.supersetGroup = labeled.group
                                    exported.supersetOrder = labeled.order
                                }
                                return exported
                            }
                        )
                    }
                    return RoutineSharingDay(
                        name: template.dayName,
                        exercises: template.slots.map { slot in
                            exportSlot(slot, daySlots: template.slots)
                        }
                    )
                }
                weeks.append(
                    RoutineSharingWeek(
                        weekIndex: weekIndex,
                        name: "Week \(weekIndex)",
                        days: days
                    )
                )
                weekIndex += 1
            }
        }
        return RoutineSharingDocument(
            schemaVersion: RoutineSharingDocument.currentSchemaVersion,
            kind: .program,
            name: program.name,
            exportedAt: iso8601(exportedAt),
            sessionsPerWeek: program.defaultSessionsPerWeek,
            weeks: weeks
        )
    }

    static func jsonFile(for document: RoutineSharingDocument) throws -> URL {
        let data = try RoutineSharingCodec.encode(document)
        let slug = sanitizedFileName(document.name)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Carbide-\(slug).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func exportExercise(
        _ row: WorkoutExercise,
        index: Int,
        library: [Exercise],
        assignments: [RoutineSupersetAssignment]
    ) -> RoutineSharingExercise {
        let assignment = assignment(for: row, index: index, in: assignments)
        let exportedWeight = shareableWeight(from: row)
        return RoutineSharingExercise(
            name: displayName(for: row, library: library),
            sets: max(1, row.recommendedSets),
            reps: row.recommendedReps.isEmpty ? "8-12" : row.recommendedReps,
            weight: exportedWeight?.weight,
            weightUnit: exportedWeight?.unit,
            restSeconds: row.defaultRestTime,
            supersetGroup: assignment.map { groupLetter(for: $0.groupId, in: assignments) },
            supersetOrder: assignment?.orderInGroup,
            notes: nil
        )
    }

    private static func exportSlot(
        _ slot: SplitBuilderEditableSlot,
        daySlots: [SplitBuilderEditableSlot]
    ) -> RoutineSharingExercise {
        let name = (slot.suggestedExerciseName ?? slot.label)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let labeled = groupingLabels(for: daySlots)[slot.id]
        return RoutineSharingExercise(
            name: name.isEmpty ? "Exercise" : name,
            sets: max(1, slot.sets),
            reps: slot.reps.isEmpty ? "8-12" : slot.reps,
            restSeconds: slot.restSeconds,
            supersetGroup: labeled?.group,
            supersetOrder: labeled?.order,
            notes: slot.notes
        )
    }

    static func assignment(
        for row: WorkoutExercise,
        index: Int,
        in assignments: [RoutineSupersetAssignment]
    ) -> RoutineSupersetAssignment? {
        if let match = assignments.first(where: { $0.workoutExerciseID == row.id }) {
            return match
        }
        return assignments.first { $0.workoutExerciseID == nil && $0.exerciseIndex == index }
    }

    static func groupingLabels(for slots: [SplitBuilderEditableSlot]) -> [UUID: (group: String, order: Int)] {
        var membersByKey: [String: [UUID]] = [:]
        var keyOrder: [String] = []
        for slot in slots {
            guard let grouping = slot.grouping, grouping.kind != .standalone else { continue }
            let memberIDs = Set(grouping.partnerSlotIds + [slot.id])
            let key = memberIDs.map(\.uuidString).sorted().joined(separator: ",")
            if membersByKey[key] == nil {
                keyOrder.append(key)
                membersByKey[key] = slots.compactMap { memberIDs.contains($0.id) ? $0.id : nil }
            }
        }
        var labels: [UUID: (group: String, order: Int)] = [:]
        for (groupIndex, key) in keyOrder.enumerated() {
            let letter = String(UnicodeScalar(65 + (groupIndex % 26))!)
            for (order, id) in (membersByKey[key] ?? []).enumerated() {
                labels[id] = (letter, order)
            }
        }
        return labels
    }

    static func prefilledSets(from row: WorkoutExercise) -> [LoggedSet] {
        guard isImportedWeightTarget(from: row), let weight = targetWeight(from: row) else { return [] }
        let unit = targetWeightUnit(from: row) ?? .lb
        let storedPounds = unit == .kg
            ? WeightStoreConversion.storedPounds(displayValue: weight, unit: .kilograms)
            : weight
        let reps = firstRepCount(row.recommendedReps)
        return (0..<max(1, row.recommendedSets)).map { _ in
            LoggedSet(
                id: UUID(),
                weight: storedPounds,
                reps: reps,
                restTime: row.defaultRestTime,
                timestamp: Date(),
                setType: .working
            )
        }
    }

    private static func displayName(for row: WorkoutExercise, library: [Exercise]) -> String {
        if let id = row.exerciseId, let match = library.first(where: { $0.id == id }) {
            return match.name
        }
        if let snap = row.snapshot, !snap.nameAtTimeOfLog.isEmpty {
            return snap.nameAtTimeOfLog
        }
        if !row.slotLabel.isEmpty { return row.slotLabel }
        return "Exercise"
    }

    static func targetWeight(from row: WorkoutExercise) -> Double? {
        let config = row.recommendedConfigBySet.first ?? [:]
        if let raw = config[weightConfigKey] ?? config[legacyWeightConfigKey] {
            return Double(raw)
        }
        return nil
    }

    /// Import writes a load together with its unit (or the legacy carbide keys).
    /// A lone custom setup field named `Weight` is not an imported target.
    static func isImportedWeightTarget(from row: WorkoutExercise) -> Bool {
        let config = row.recommendedConfigBySet.first ?? [:]
        if let raw = config[legacyWeightConfigKey], Double(raw) != nil {
            return true
        }
        guard config[weightUnitConfigKey] != nil else { return false }
        return targetWeight(from: row) != nil
    }

    static func targetWeightUnit(from row: WorkoutExercise) -> RoutineSharingWeightUnit? {
        guard targetWeight(from: row) != nil else { return nil }
        let config = row.recommendedConfigBySet.first ?? [:]
        if let raw = config[weightUnitConfigKey] ?? config[legacyWeightUnitConfigKey],
           let unit = RoutineSharingWeightUnit(rawValue: raw) {
            return unit
        }
        return .lb
    }

    /// Drops stored loads that import validation would reject, so sharing still works.
    private static func shareableWeight(
        from row: WorkoutExercise
    ) -> (weight: Double, unit: RoutineSharingWeightUnit)? {
        guard let weight = targetWeight(from: row) else { return nil }
        let unit = targetWeightUnit(from: row) ?? .lb
        guard RoutineSharingCodec.isShareableWeight(weight, unit: unit) else { return nil }
        return (weight, unit)
    }

    private static func firstRepCount(_ reps: String) -> Int {
        let digits = reps.split { !$0.isNumber }.first
        return Int(digits ?? "") ?? 0
    }

    private static func groupLetter(for groupId: UUID, in assignments: [RoutineSupersetAssignment]) -> String {
        var seen: [UUID] = []
        for assignment in assignments where !seen.contains(assignment.groupId) {
            seen.append(assignment.groupId)
        }
        let index = seen.firstIndex(of: groupId) ?? 0
        let scalar = UnicodeScalar(65 + (index % 26))!
        return String(scalar)
    }

    private static func iso8601(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private static func sanitizedFileName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let filtered = String(trimmed.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        let collapsed = filtered.replacingOccurrences(of: " ", with: "-")
        return collapsed.isEmpty ? "Routine" : collapsed
    }
}
