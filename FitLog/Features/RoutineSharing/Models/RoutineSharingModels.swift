//
//  RoutineSharingModels.swift
//  FitLog
//
//  Versioned JSON values for routine and program sharing. Foundation only.
//

import Foundation

enum RoutineSharingKind: String, Codable, Equatable, Sendable {
    case routine
    case program
}

enum RoutineSharingWeightUnit: String, Codable, Equatable, Sendable {
    case lb
    case kg
}

struct RoutineSharingExercise: Codable, Equatable, Sendable {
    var name: String
    var sets: Int
    var reps: String
    var weight: Double?
    var weightUnit: RoutineSharingWeightUnit?
    var restSeconds: Int?
    var supersetGroup: String?
    var supersetOrder: Int?
    var notes: String?

    init(
        name: String,
        sets: Int,
        reps: String,
        weight: Double? = nil,
        weightUnit: RoutineSharingWeightUnit? = nil,
        restSeconds: Int? = nil,
        supersetGroup: String? = nil,
        supersetOrder: Int? = nil,
        notes: String? = nil
    ) {
        self.name = name
        self.sets = sets
        self.reps = reps
        self.weight = weight
        self.weightUnit = weightUnit
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.supersetOrder = supersetOrder
        self.notes = notes
    }
}

struct RoutineSharingDay: Codable, Equatable, Sendable {
    var name: String
    var exercises: [RoutineSharingExercise]
}

struct RoutineSharingWeek: Codable, Equatable, Sendable {
    var weekIndex: Int
    var name: String?
    var days: [RoutineSharingDay]
}

struct RoutineSharingDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1
    static let maxSets = 20
    static let minSets = 1

    var schemaVersion: Int
    var kind: RoutineSharingKind
    var name: String
    var exportedAt: String?
    var sessionsPerWeek: Int?
    var weeks: [RoutineSharingWeek]

    var allExerciseNames: [String] {
        weeks.flatMap(\.days).flatMap(\.exercises).map(\.name)
    }

    var dayCount: Int {
        weeks.reduce(0) { $0 + $1.days.count }
    }
}

enum RoutineSharingError: LocalizedError, Equatable {
    case malformedJSON
    case unsupportedSchemaVersion(Int)
    case emptyStructure
    case invalidStructure(String)
    case oversizedShareLink
    case oversizedFile
    case corruptShareLink
    case unreadableFile
    case nameCollisionNeedsConfirmation
    case activeProgramChoiceRequired
    case nothingToImport

    var errorDescription: String? {
        switch self {
        case .malformedJSON:
            return "This file isn’t valid Carbide routine JSON."
        case .unsupportedSchemaVersion(let version):
            return "This routine uses schema version \(version), which this version of Carbide can’t import."
        case .emptyStructure:
            return "This routine or program has no workouts to import."
        case .invalidStructure(let detail):
            return detail
        case .oversizedShareLink:
            return "This share link is too large. Ask for a JSON file instead."
        case .oversizedFile:
            return "This JSON file is too large to import."
        case .corruptShareLink:
            return "This share link is damaged or incomplete."
        case .unreadableFile:
            return "Could not read the selected file."
        case .nameCollisionNeedsConfirmation:
            return "A routine with this name already exists. Confirm creating a new copy."
        case .activeProgramChoiceRequired:
            return "A program is already active. Choose whether to replace it or import the workouts only."
        case .nothingToImport:
            return "There is nothing to import."
        }
    }
}

struct RoutineSharingLimitationFlag: Equatable, Sendable, Identifiable {
    var id: String { "\(exerciseNameKey)-\(mode)-\(regions.joined(separator: ","))" }
    var exerciseName: String
    var exerciseNameKey: String
    var mode: String
    var regions: [String]
    var summary: String
}

struct RoutineSharingPreview: Equatable, Sendable {
    var document: RoutineSharingDocument
    var mappingRows: [CSVExerciseMappingRow]
    var limitationFlags: [RoutineSharingLimitationFlag]
    var collidingWorkoutNames: [String]
    /// Name of the program already occupying the single active-program slot.
    var activeProgramName: String?

    var requiresNameCollisionConfirmation: Bool {
        !collidingWorkoutNames.isEmpty
    }

    var requiresActiveProgramChoice: Bool {
        document.kind == .program && activeProgramName != nil
    }

    var matchedMappingRows: [CSVExerciseMappingRow] {
        mappingRows.filter { $0.group == .matched }
    }

    var suggestedMappingRows: [CSVExerciseMappingRow] {
        mappingRows.filter { $0.group == .suggested }
    }

    var unmatchedMappingRows: [CSVExerciseMappingRow] {
        mappingRows.filter { $0.group == .unmatched }
    }
}

enum RoutineSharingCollisionResolution: Equatable, Sendable {
    case createAsNew
}

enum RoutineSharingProgramImportMode: Equatable, Sendable {
    case replaceActiveProgram
    case importWorkoutsOnly
}

struct RoutineSharingCommitPlan: Equatable, Sendable {
    var customExercises: [Exercise]
    var workouts: [Workout]
    var program: DynamicProgram?
    var materializedTemplateWorkoutIds: [UUID: UUID]
    var supersetsByWorkoutID: [UUID: [RoutineSupersetAssignment]]
    var mappingRows: [CSVExerciseMappingRow]
}

struct RoutineSupersetAssignment: Codable, Equatable, Sendable {
    var exerciseIndex: Int
    var groupId: UUID
    var orderInGroup: Int
    var kind: String
    /// Library row identity so later reorders still restore the original pairing.
    var workoutExerciseID: UUID?

    init(
        exerciseIndex: Int,
        groupId: UUID,
        orderInGroup: Int,
        kind: String,
        workoutExerciseID: UUID? = nil
    ) {
        self.exerciseIndex = exerciseIndex
        self.groupId = groupId
        self.orderInGroup = orderInGroup
        self.kind = kind
        self.workoutExerciseID = workoutExerciseID
    }
}

enum RoutineSharingImportSource: Equatable, Sendable {
    case jsonFile
    case shareLink
    case pastedLink
}
