//
//  RoutineSharingExportService.swift
//  FitLog
//
//  Builds schemaVersion 1 documents from library workouts and programs.
//

import Foundation

enum RoutineSharingExportService {
    static let weightConfigKey = "carbideTargetWeight"
    static let weightUnitConfigKey = "carbideTargetWeightUnit"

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
                                   let grouping = template.slots[safe: index]?.grouping,
                                   grouping.kind != .standalone {
                                    exported.supersetGroup = grouping.kind.rawValue
                                    exported.supersetOrder = index
                                }
                                return exported
                            }
                        )
                    }
                    return RoutineSharingDay(
                        name: template.dayName,
                        exercises: template.slots.enumerated().map { index, slot in
                            exportSlot(slot, index: index, daySlots: template.slots)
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
        let assignment = assignments.first { $0.exerciseIndex == index }
        return RoutineSharingExercise(
            name: displayName(for: row, library: library),
            sets: max(1, row.recommendedSets),
            reps: row.recommendedReps.isEmpty ? "8-12" : row.recommendedReps,
            weight: targetWeight(from: row),
            weightUnit: targetWeightUnit(from: row),
            restSeconds: row.defaultRestTime,
            supersetGroup: assignment.map { groupLetter(for: $0.groupId, in: assignments) },
            supersetOrder: assignment?.orderInGroup,
            notes: nil
        )
    }

    private static func exportSlot(
        _ slot: SplitBuilderEditableSlot,
        index: Int,
        daySlots: [SplitBuilderEditableSlot]
    ) -> RoutineSharingExercise {
        let name = (slot.suggestedExerciseName ?? slot.label)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var group: String?
        var order: Int?
        if let grouping = slot.grouping, grouping.kind != .standalone {
            group = grouping.kind.rawValue
            let partners = Set(grouping.partnerSlotIds + [slot.id])
            let members = daySlots.enumerated().filter { partners.contains($0.element.id) }
            order = members.firstIndex(where: { $0.element.id == slot.id }) ?? index
        }
        return RoutineSharingExercise(
            name: name.isEmpty ? "Exercise" : name,
            sets: max(1, slot.sets),
            reps: slot.reps.isEmpty ? "8-12" : slot.reps,
            restSeconds: slot.restSeconds,
            supersetGroup: group,
            supersetOrder: order,
            notes: slot.notes
        )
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

    private static func targetWeight(from row: WorkoutExercise) -> Double? {
        guard let raw = row.recommendedConfigBySet.first?[weightConfigKey] else { return nil }
        return Double(raw)
    }

    private static func targetWeightUnit(from row: WorkoutExercise) -> RoutineSharingWeightUnit? {
        guard targetWeight(from: row) != nil else { return nil }
        if let raw = row.recommendedConfigBySet.first?[weightUnitConfigKey],
           let unit = RoutineSharingWeightUnit(rawValue: raw) {
            return unit
        }
        return .lb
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
