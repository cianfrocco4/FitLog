//
//  InSessionCoachActionModels.swift
//  FitLog
//
//  Strongly typed mid-workout Coach actions: swap, target adjust, warm-ups.
//

import Foundation

enum InSessionCoachActionKind: String, Equatable, Sendable, Codable {
    case swapExercise = "swap_exercise"
    case adjustTarget = "adjust_target"
    case addWarmupSets = "add_warmup_sets"

    static func parse(_ raw: String) -> InSessionCoachActionKind? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        switch key {
        case "swap_exercise", "swap", "swapexercise":
            return .swapExercise
        case "adjust_target", "adjust_target_load", "adjust_load", "apply_session_adjustment", "adjusttarget":
            return .adjustTarget
        case "add_warmup_sets", "add_warmups", "add_warm_up_sets", "warmup", "addwarmupsets":
            return .addWarmupSets
        default:
            return nil
        }
    }
}

struct InSessionCoachWarmupSet: Equatable, Sendable, Codable {
    var weight: Double
    var reps: Int
    var unit: String?

    init(weight: Double, reps: Int, unit: String? = nil) {
        self.weight = weight
        self.reps = reps
        self.unit = unit
    }
}

struct InSessionCoachActionPayload: Equatable, Sendable {
    var kind: InSessionCoachActionKind
    var exerciseId: UUID?
    var exerciseName: String?
    var targetWeight: Double?
    var targetReps: Int?
    var unit: String?
    var warmupCount: Int?
    var warmupSets: [InSessionCoachWarmupSet]
    /// True when the reply included a `warmupSets` array, even if every entry was invalid.
    var warmupSetsExplicit: Bool
    /// True when `targetWeight` is already stored pounds (`targetWeightLb`).
    var weightIsStoredPounds: Bool

    init(
        kind: InSessionCoachActionKind,
        exerciseId: UUID? = nil,
        exerciseName: String? = nil,
        targetWeight: Double? = nil,
        targetReps: Int? = nil,
        unit: String? = nil,
        warmupCount: Int? = nil,
        warmupSets: [InSessionCoachWarmupSet] = [],
        warmupSetsExplicit: Bool = false,
        weightIsStoredPounds: Bool = false
    ) {
        self.kind = kind
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.targetWeight = targetWeight
        self.targetReps = targetReps
        self.unit = unit
        self.warmupCount = warmupCount
        self.warmupSets = warmupSets
        self.warmupSetsExplicit = warmupSetsExplicit
        self.weightIsStoredPounds = weightIsStoredPounds
    }
}

struct InSessionCoachParseResult: Equatable, Sendable {
    var displayText: String
    var payload: InSessionCoachActionPayload?
}

struct InSessionCoachValidatedAction: Equatable, Sendable, Identifiable {
    var id: UUID
    var kind: InSessionCoachActionKind
    var summary: String
    var swapExercise: Exercise?
    var remainingSetCount: Int
    var targetWeightLb: Double?
    var targetReps: Int?
    var warmupSets: [WarmupSetPrescription]

    init(
        id: UUID = UUID(),
        kind: InSessionCoachActionKind,
        summary: String,
        swapExercise: Exercise? = nil,
        remainingSetCount: Int = 0,
        targetWeightLb: Double? = nil,
        targetReps: Int? = nil,
        warmupSets: [WarmupSetPrescription] = []
    ) {
        self.id = id
        self.kind = kind
        self.summary = summary
        self.swapExercise = swapExercise
        self.remainingSetCount = remainingSetCount
        self.targetWeightLb = targetWeightLb
        self.targetReps = targetReps
        self.warmupSets = warmupSets
    }
}

struct InSessionCoachLiveContext: Equatable, Sendable {
    var exerciseIndex: Int
    var exerciseId: UUID?
    var exerciseName: String
    var equipmentLabel: String
    var displayUnit: WeightDisplayUnit
    var remainingSetCount: Int
    var recommendedSets: Int
    var workingSetCount: Int
    var currentTargetWeightLb: Double?
    var currentTargetReps: Int?
    var recommendedReps: String
    var defaultRestTime: Int
    /// Exercise ids already present on other rows in the live session.
    var occupiedExerciseIds: Set<UUID>

    init(
        exerciseIndex: Int,
        exerciseId: UUID?,
        exerciseName: String,
        equipmentLabel: String,
        displayUnit: WeightDisplayUnit,
        remainingSetCount: Int,
        recommendedSets: Int,
        workingSetCount: Int,
        currentTargetWeightLb: Double?,
        currentTargetReps: Int?,
        recommendedReps: String,
        defaultRestTime: Int = 90,
        occupiedExerciseIds: Set<UUID> = []
    ) {
        self.exerciseIndex = exerciseIndex
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.equipmentLabel = equipmentLabel
        self.displayUnit = displayUnit
        self.remainingSetCount = remainingSetCount
        self.recommendedSets = recommendedSets
        self.workingSetCount = workingSetCount
        self.currentTargetWeightLb = currentTargetWeightLb
        self.currentTargetReps = currentTargetReps
        self.recommendedReps = recommendedReps
        self.defaultRestTime = defaultRestTime
        self.occupiedExerciseIds = occupiedExerciseIds
    }
}

struct InSessionCoachMessage: Identifiable, Equatable, Sendable {
    let id: UUID
    var isUser: Bool
    var text: String
    var action: InSessionCoachValidatedAction?
    var isApplied: Bool
    /// Local failure copy is shown in the pane but omitted from later Coach turns.
    var isFailureNotice: Bool

    init(
        id: UUID = UUID(),
        isUser: Bool,
        text: String,
        action: InSessionCoachValidatedAction? = nil,
        isApplied: Bool = false,
        isFailureNotice: Bool = false
    ) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.action = action
        self.isApplied = isApplied
        self.isFailureNotice = isFailureNotice
    }
}

enum InSessionCoachBounds {
    static let minReps = 1
    static let maxReps = 50
    static let minWeightLb = 0.0
    static let maxWeightLb = 1500.0
    static let minWarmupCount = 1
    static let maxWarmupCount = 6
}
