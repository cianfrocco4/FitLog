//
//  CoachActionCardModels.swift
//  FitLog
//
//  v1.3 Coach action-card schema: typed payloads, diffs, and card state.
//  Foundation only — no persistence, UI, or networking.
//

import Foundation

enum CoachActionSchemaVersion {
    static let current = 1
}

enum CoachActionPOSIX {
    static let locale = Locale(identifier: "en_US_POSIX")

    static var gregorianUTC: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }

    /// Strict `yyyy-MM-dd` that also exists on the Gregorian calendar.
    static func isValidISODayKey(_ raw: String) -> Bool {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.count == 10 else { return false }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else { return false }

        var components = DateComponents()
        components.calendar = gregorianUTC
        components.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        components.year = year
        components.month = month
        components.day = day
        guard let date = gregorianUTC.date(from: components) else { return false }
        let roundTrip = gregorianUTC.dateComponents([.year, .month, .day], from: date)
        return roundTrip.year == year && roundTrip.month == month && roundTrip.day == day
    }

    static func formatDecimal(_ value: Double, maxFractionDigits: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxFractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(maxFractionDigits)f", locale: locale, value)
    }

    static func formatWeight(storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(formatDecimal(display)) \(unit.shortLabel)"
    }
}

// MARK: - Payload enums

enum CoachActionSwapTargetScope: String, Codable, Equatable, Sendable {
    case activeSession = "active_session"
    case todayWorkout = "today_workout"
    case programDay = "program_day"
}

enum CoachMesocycleDayOperation: String, Codable, Equatable, Sendable {
    case renameFocus = "rename_focus"
    case setRestDay = "set_rest_day"
    case adjustVolume = "adjust_volume"
    case swapDays = "swap_days"
}

enum CoachActionKindV13: String, Codable, Equatable, Sendable {
    case swapExercise = "swap_exercise"
    case editMesocycleDay = "edit_mesocycle_day"
    case applySessionAdjustment = "apply_session_adjustment"
}

// MARK: - Payloads

struct SwapExercisePayload: Codable, Equatable, Sendable {
    var targetScope: CoachActionSwapTargetScope
    var fromExerciseId: UUID
    var toExerciseId: UUID
    var preservePrescription: Bool
    var recommendedSets: Int?
    var recommendedReps: String?
    var programDayKey: String?
    var applyToTemplate: Bool

    init(
        targetScope: CoachActionSwapTargetScope,
        fromExerciseId: UUID,
        toExerciseId: UUID,
        preservePrescription: Bool = true,
        recommendedSets: Int? = nil,
        recommendedReps: String? = nil,
        programDayKey: String? = nil,
        applyToTemplate: Bool = false
    ) {
        self.targetScope = targetScope
        self.fromExerciseId = fromExerciseId
        self.toExerciseId = toExerciseId
        self.preservePrescription = preservePrescription
        self.recommendedSets = recommendedSets
        self.recommendedReps = recommendedReps
        self.programDayKey = programDayKey
        self.applyToTemplate = applyToTemplate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        targetScope = try container.decode(CoachActionSwapTargetScope.self, forKey: .targetScope)
        fromExerciseId = try container.decode(UUID.self, forKey: .fromExerciseId)
        toExerciseId = try container.decode(UUID.self, forKey: .toExerciseId)
        preservePrescription = try container.decodeIfPresent(Bool.self, forKey: .preservePrescription) ?? true
        recommendedSets = try container.decodeIfPresent(Int.self, forKey: .recommendedSets)
        recommendedReps = try container.decodeIfPresent(String.self, forKey: .recommendedReps)
        programDayKey = try container.decodeIfPresent(String.self, forKey: .programDayKey)
        applyToTemplate = try CoachActionDecoding.decodeApplyToTemplate(from: container)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(targetScope, forKey: .targetScope)
        try container.encode(fromExerciseId, forKey: .fromExerciseId)
        try container.encode(toExerciseId, forKey: .toExerciseId)
        try container.encode(preservePrescription, forKey: .preservePrescription)
        try container.encodeIfPresent(recommendedSets, forKey: .recommendedSets)
        try container.encodeIfPresent(recommendedReps, forKey: .recommendedReps)
        try container.encodeIfPresent(programDayKey, forKey: .programDayKey)
        try container.encode(applyToTemplate, forKey: .applyToTemplate)
    }

    private enum CodingKeys: String, CodingKey {
        case targetScope, fromExerciseId, toExerciseId, preservePrescription
        case recommendedSets, recommendedReps, programDayKey, applyToTemplate, saveToTemplate
    }
}

struct EditMesocycleDayPayload: Codable, Equatable, Sendable {
    var dayKey: String?
    var dayIndex: Int?
    var operation: CoachMesocycleDayOperation
    var newFocusLabel: String?
    var swapWithDayIndex: Int?
    var volumeMultiplier: Double?
    var setDelta: Int?
    var applyToTemplate: Bool

    init(
        dayKey: String? = nil,
        dayIndex: Int? = nil,
        operation: CoachMesocycleDayOperation,
        newFocusLabel: String? = nil,
        swapWithDayIndex: Int? = nil,
        volumeMultiplier: Double? = nil,
        setDelta: Int? = nil,
        applyToTemplate: Bool = false
    ) {
        self.dayKey = dayKey
        self.dayIndex = dayIndex
        self.operation = operation
        self.newFocusLabel = newFocusLabel
        self.swapWithDayIndex = swapWithDayIndex
        self.volumeMultiplier = volumeMultiplier
        self.setDelta = setDelta
        self.applyToTemplate = applyToTemplate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dayKey = try container.decodeIfPresent(String.self, forKey: .dayKey)
        dayIndex = try container.decodeIfPresent(Int.self, forKey: .dayIndex)
        operation = try container.decode(CoachMesocycleDayOperation.self, forKey: .operation)
        newFocusLabel = try container.decodeIfPresent(String.self, forKey: .newFocusLabel)
        swapWithDayIndex = try container.decodeIfPresent(Int.self, forKey: .swapWithDayIndex)
        volumeMultiplier = try container.decodeIfPresent(Double.self, forKey: .volumeMultiplier)
        setDelta = try container.decodeIfPresent(Int.self, forKey: .setDelta)
        applyToTemplate = try CoachActionDecoding.decodeApplyToTemplate(from: container)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(dayKey, forKey: .dayKey)
        try container.encodeIfPresent(dayIndex, forKey: .dayIndex)
        try container.encode(operation, forKey: .operation)
        try container.encodeIfPresent(newFocusLabel, forKey: .newFocusLabel)
        try container.encodeIfPresent(swapWithDayIndex, forKey: .swapWithDayIndex)
        try container.encodeIfPresent(volumeMultiplier, forKey: .volumeMultiplier)
        try container.encodeIfPresent(setDelta, forKey: .setDelta)
        try container.encode(applyToTemplate, forKey: .applyToTemplate)
    }

    private enum CodingKeys: String, CodingKey {
        case dayKey, dayIndex, operation, newFocusLabel, swapWithDayIndex
        case volumeMultiplier, setDelta, applyToTemplate, saveToTemplate
    }
}

struct ApplySessionAdjustmentPayload: Codable, Equatable, Sendable {
    var exerciseId: UUID
    var targetWeightLb: Double?
    var targetReps: Int?
    var targetSets: Int?
    var targetRPE: Double?
    var applyToTemplate: Bool
    var reason: String

    init(
        exerciseId: UUID,
        targetWeightLb: Double? = nil,
        targetReps: Int? = nil,
        targetSets: Int? = nil,
        targetRPE: Double? = nil,
        applyToTemplate: Bool = false,
        reason: String
    ) {
        self.exerciseId = exerciseId
        self.targetWeightLb = targetWeightLb
        self.targetReps = targetReps
        self.targetSets = targetSets
        self.targetRPE = targetRPE
        self.applyToTemplate = applyToTemplate
        self.reason = reason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exerciseId = try container.decode(UUID.self, forKey: .exerciseId)
        targetWeightLb = try container.decodeIfPresent(Double.self, forKey: .targetWeightLb)
        targetReps = try container.decodeIfPresent(Int.self, forKey: .targetReps)
        targetSets = try container.decodeIfPresent(Int.self, forKey: .targetSets)
        targetRPE = try container.decodeIfPresent(Double.self, forKey: .targetRPE)
        applyToTemplate = try CoachActionDecoding.decodeApplyToTemplate(from: container)
        reason = try container.decode(String.self, forKey: .reason)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(exerciseId, forKey: .exerciseId)
        try container.encodeIfPresent(targetWeightLb, forKey: .targetWeightLb)
        try container.encodeIfPresent(targetReps, forKey: .targetReps)
        try container.encodeIfPresent(targetSets, forKey: .targetSets)
        try container.encodeIfPresent(targetRPE, forKey: .targetRPE)
        try container.encode(applyToTemplate, forKey: .applyToTemplate)
        try container.encode(reason, forKey: .reason)
    }

    private enum CodingKeys: String, CodingKey {
        case exerciseId, targetWeightLb, targetReps, targetSets, targetRPE
        case applyToTemplate, saveToTemplate, reason
    }
}

enum CoachActionPayload: Equatable, Sendable {
    case swapExercise(SwapExercisePayload)
    case editMesocycleDay(EditMesocycleDayPayload)
    case applySessionAdjustment(ApplySessionAdjustmentPayload)
    case navigation(CoachChatActionKind)

    var applyToTemplate: Bool {
        switch self {
        case .swapExercise(let payload): return payload.applyToTemplate
        case .editMesocycleDay(let payload): return payload.applyToTemplate
        case .applySessionAdjustment(let payload): return payload.applyToTemplate
        case .navigation: return false
        }
    }

    var kindRawValue: String {
        switch self {
        case .swapExercise: return CoachActionKindV13.swapExercise.rawValue
        case .editMesocycleDay: return CoachActionKindV13.editMesocycleDay.rawValue
        case .applySessionAdjustment: return CoachActionKindV13.applySessionAdjustment.rawValue
        case .navigation(let kind): return kind.rawValue
        }
    }
}

extension CoachActionPayload: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, swapExercise, editMesocycleDay, applySessionAdjustment, navigation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "swapExercise", CoachActionKindV13.swapExercise.rawValue:
            self = .swapExercise(try container.decode(SwapExercisePayload.self, forKey: .swapExercise))
        case "editMesocycleDay", CoachActionKindV13.editMesocycleDay.rawValue:
            self = .editMesocycleDay(try container.decode(EditMesocycleDayPayload.self, forKey: .editMesocycleDay))
        case "applySessionAdjustment", CoachActionKindV13.applySessionAdjustment.rawValue:
            self = .applySessionAdjustment(try container.decode(ApplySessionAdjustmentPayload.self, forKey: .applySessionAdjustment))
        case "navigation":
            self = .navigation(try container.decode(CoachChatActionKind.self, forKey: .navigation))
        default:
            if let kind = CoachChatActionKind(rawValue: type) {
                self = .navigation(kind)
            } else {
                throw DecodingError.dataCorruptedError(
                    forKey: .type,
                    in: container,
                    debugDescription: "Unknown coach action payload type \(type)"
                )
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .swapExercise(let payload):
            try container.encode("swapExercise", forKey: .type)
            try container.encode(payload, forKey: .swapExercise)
        case .editMesocycleDay(let payload):
            try container.encode("editMesocycleDay", forKey: .type)
            try container.encode(payload, forKey: .editMesocycleDay)
        case .applySessionAdjustment(let payload):
            try container.encode("applySessionAdjustment", forKey: .type)
            try container.encode(payload, forKey: .applySessionAdjustment)
        case .navigation(let kind):
            try container.encode("navigation", forKey: .type)
            try container.encode(kind, forKey: .navigation)
        }
    }
}

// MARK: - Diff / card state

struct CoachActionDiff: Codable, Equatable, Sendable {
    var beforeSummary: String
    var afterSummary: String
    var compactPill: String

    init(beforeSummary: String, afterSummary: String, compactPill: String) {
        self.beforeSummary = beforeSummary
        self.afterSummary = afterSummary
        self.compactPill = compactPill
    }
}

enum CoachActionCardState: Equatable, Sendable {
    case ready
    case disabled(reason: String)
    case applied
    case undone
}

extension CoachActionCardState: Codable {
    private enum CodingKeys: String, CodingKey {
        case status, reason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let status = try container.decode(String.self, forKey: .status)
        switch status {
        case "ready": self = .ready
        case "disabled":
            self = .disabled(reason: try container.decode(String.self, forKey: .reason))
        case "applied": self = .applied
        case "undone": self = .undone
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .status,
                in: container,
                debugDescription: "Unknown coach action card state \(status)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .ready:
            try container.encode("ready", forKey: .status)
        case .disabled(let reason):
            try container.encode("disabled", forKey: .status)
            try container.encode(reason, forKey: .reason)
        case .applied:
            try container.encode("applied", forKey: .status)
        case .undone:
            try container.encode("undone", forKey: .status)
        }
    }
}

// MARK: - Proposal / validated card

struct CoachActionProposal: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var schemaVersion: Int
    var title: String
    var detail: String
    var payload: CoachActionPayload
    var applyToTemplate: Bool
    /// Legacy Coach navigation notes, used by `openProgramBuilder`.
    var prefill: String?

    init(
        id: UUID = UUID(),
        schemaVersion: Int = CoachActionSchemaVersion.current,
        title: String,
        detail: String,
        payload: CoachActionPayload,
        applyToTemplate: Bool? = nil,
        prefill: String? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.title = title
        self.detail = detail
        self.payload = payload
        self.applyToTemplate = applyToTemplate ?? payload.applyToTemplate
        self.prefill = prefill
    }
}

struct ValidatedCoachActionCard: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var schemaVersion: Int
    var title: String
    var detail: String
    var payload: CoachActionPayload
    var diff: CoachActionDiff?
    var state: CoachActionCardState
    var applyToTemplate: Bool
    var prefill: String?

    init(
        id: UUID,
        schemaVersion: Int,
        title: String,
        detail: String,
        payload: CoachActionPayload,
        diff: CoachActionDiff?,
        state: CoachActionCardState,
        applyToTemplate: Bool,
        prefill: String? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.title = title
        self.detail = detail
        self.payload = payload
        self.diff = diff
        self.state = state
        self.applyToTemplate = applyToTemplate
        self.prefill = prefill
    }

    init(proposal: CoachActionProposal, payload: CoachActionPayload, diff: CoachActionDiff?, state: CoachActionCardState) {
        self.init(
            id: proposal.id,
            schemaVersion: proposal.schemaVersion,
            title: proposal.title,
            detail: proposal.detail,
            payload: payload,
            diff: diff,
            state: state,
            applyToTemplate: payload.applyToTemplate,
            prefill: proposal.prefill
        )
    }
}

// MARK: - Diagnostics

enum CoachActionRejectionReason: String, Codable, Equatable, Sendable {
    case unsupportedSchemaVersion
    case malformedJSON
    case truncatedJSON
    case unknownKind
    case missingRequiredField
    case invalidField
    case outOfRange
    case unverifiedExercise
    case sameExerciseSwap
    case unsafeLoadJump
    case missingProgramDayKey
    case exerciseNotInTarget
    case invalidDayKey
    case missingDayIdentifier
}

struct CoachActionRejection: Codable, Equatable, Sendable {
    var index: Int?
    var kind: String?
    var reason: CoachActionRejectionReason
    var message: String

    init(
        index: Int? = nil,
        kind: String? = nil,
        reason: CoachActionRejectionReason,
        message: String
    ) {
        self.index = index
        self.kind = kind
        self.reason = reason
        self.message = message
    }
}

struct CoachActionParseResult: Equatable, Sendable {
    var reply: String
    var schemaVersion: Int?
    var proposals: [CoachActionProposal]
    var rejections: [CoachActionRejection]
}

enum CoachActionValidationOutcome: Equatable, Sendable {
    case accepted(ValidatedCoachActionCard)
    case rejected(CoachActionRejection)
}

// MARK: - Validation context snapshots

struct CoachActionExerciseSnapshot: Equatable, Sendable {
    var exerciseId: UUID
    var name: String
    var workingWeightLb: Double?
    var reps: Int?
    var sets: Int
    var recommendedReps: String
    var rpe: Double?

    init(
        exerciseId: UUID,
        name: String,
        workingWeightLb: Double? = nil,
        reps: Int? = nil,
        sets: Int = 3,
        recommendedReps: String = "8-12",
        rpe: Double? = nil
    ) {
        self.exerciseId = exerciseId
        self.name = name
        self.workingWeightLb = workingWeightLb
        self.reps = reps
        self.sets = sets
        self.recommendedReps = recommendedReps
        self.rpe = rpe
    }
}

struct CoachActionMesocycleDaySnapshot: Equatable, Sendable {
    var dayIndex: Int
    var dayKey: String?
    var dayName: String
    var focusLabel: String
    var isRestDay: Bool
    var exercises: [CoachActionExerciseSnapshot]

    init(
        dayIndex: Int,
        dayKey: String? = nil,
        dayName: String,
        focusLabel: String,
        isRestDay: Bool = false,
        exercises: [CoachActionExerciseSnapshot] = []
    ) {
        self.dayIndex = dayIndex
        self.dayKey = dayKey
        self.dayName = dayName
        self.focusLabel = focusLabel
        self.isRestDay = isRestDay
        self.exercises = exercises
    }
}

struct CoachActionValidationContext: Sendable {
    var exercisesById: [UUID: Exercise]
    var activeSessionExercises: [CoachActionExerciseSnapshot]?
    var todayWorkoutExercises: [CoachActionExerciseSnapshot]?
    var programDayExercisesByKey: [String: [CoachActionExerciseSnapshot]]
    var mesocycleDays: [CoachActionMesocycleDaySnapshot]?
    var displayUnit: WeightDisplayUnit

    init(
        exercisesById: [UUID: Exercise],
        activeSessionExercises: [CoachActionExerciseSnapshot]? = nil,
        todayWorkoutExercises: [CoachActionExerciseSnapshot]? = nil,
        programDayExercisesByKey: [String: [CoachActionExerciseSnapshot]] = [:],
        mesocycleDays: [CoachActionMesocycleDaySnapshot]? = nil,
        displayUnit: WeightDisplayUnit = .pounds
    ) {
        self.exercisesById = exercisesById
        self.activeSessionExercises = activeSessionExercises
        self.todayWorkoutExercises = todayWorkoutExercises
        self.programDayExercisesByKey = programDayExercisesByKey
        self.mesocycleDays = mesocycleDays
        self.displayUnit = displayUnit
    }

    var hasActiveSession: Bool { activeSessionExercises != nil }
    var hasTodayWorkout: Bool { todayWorkoutExercises != nil || activeSessionExercises != nil }
    var hasActiveProgram: Bool { mesocycleDays != nil }
}

// MARK: - Mutable apply state

struct CoachActionPrescription: Equatable, Sendable {
    var exerciseId: UUID
    var exerciseName: String
    var sets: Int
    var reps: String
    var targetWeightLb: Double?
    var targetReps: Int?
    var targetRPE: Double?

    init(
        exerciseId: UUID,
        exerciseName: String,
        sets: Int = 3,
        reps: String = "8-12",
        targetWeightLb: Double? = nil,
        targetReps: Int? = nil,
        targetRPE: Double? = nil
    ) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.sets = sets
        self.reps = reps
        self.targetWeightLb = targetWeightLb
        self.targetReps = targetReps
        self.targetRPE = targetRPE
    }
}

struct CoachActionSessionState: Equatable, Sendable {
    var exercises: [CoachActionPrescription]

    init(exercises: [CoachActionPrescription] = []) {
        self.exercises = exercises
    }
}

struct CoachActionTemplateState: Equatable, Sendable {
    var exercises: [CoachActionPrescription]

    init(exercises: [CoachActionPrescription] = []) {
        self.exercises = exercises
    }
}

struct CoachActionMesocycleDayRecord: Equatable, Sendable {
    var dayIndex: Int
    var dayKey: String?
    var dayName: String
    var focusLabel: String
    var isRestDay: Bool
    var exercises: [CoachActionPrescription]

    init(
        dayIndex: Int,
        dayKey: String? = nil,
        dayName: String,
        focusLabel: String,
        isRestDay: Bool = false,
        exercises: [CoachActionPrescription] = []
    ) {
        self.dayIndex = dayIndex
        self.dayKey = dayKey
        self.dayName = dayName
        self.focusLabel = focusLabel
        self.isRestDay = isRestDay
        self.exercises = exercises
    }
}

struct CoachActionMutableState: Equatable, Sendable {
    var activeSession: CoachActionSessionState?
    var todayWorkout: CoachActionSessionState?
    var template: CoachActionTemplateState?
    var mesocycleDays: [CoachActionMesocycleDayRecord]
    var exerciseNamesById: [UUID: String]

    init(
        activeSession: CoachActionSessionState? = nil,
        todayWorkout: CoachActionSessionState? = nil,
        template: CoachActionTemplateState? = nil,
        mesocycleDays: [CoachActionMesocycleDayRecord] = [],
        exerciseNamesById: [UUID: String] = [:]
    ) {
        self.activeSession = activeSession
        self.todayWorkout = todayWorkout
        self.template = template
        self.mesocycleDays = mesocycleDays
        self.exerciseNamesById = exerciseNamesById
    }
}

struct CoachActionUndoSnapshot: Equatable, Sendable {
    var actionId: UUID
    var previousState: CoachActionMutableState

    init(actionId: UUID, previousState: CoachActionMutableState) {
        self.actionId = actionId
        self.previousState = previousState
    }
}

// MARK: - Decoding helpers

enum CoachActionDecoding {
    static func decodeApplyToTemplate<K: CodingKey>(
        from container: KeyedDecodingContainer<K>
    ) throws -> Bool {
        if let applyKey = K(stringValue: "applyToTemplate"),
           container.contains(applyKey) {
            return try container.decodeIfPresent(Bool.self, forKey: applyKey) ?? false
        }
        if let saveKey = K(stringValue: "saveToTemplate"),
           container.contains(saveKey) {
            return try container.decodeIfPresent(Bool.self, forKey: saveKey) ?? false
        }
        return false
    }

    static func isAbsentOrNull(_ raw: Any?) -> Bool {
        raw == nil || raw is NSNull
    }

    static func isJSONBoolean(_ raw: Any?) -> Bool {
        guard let number = raw as? NSNumber else { return false }
        // JSONSerialization bridges booleans as NSNumber. `as? Bool` also
        // succeeds for numeric 0/1, so distinguish by Objective-C type encoding.
        let encoding = String(cString: number.objCType)
        return encoding == "c" || encoding == "B"
    }

    static func boolValue(_ raw: Any?) -> Bool? {
        if isAbsentOrNull(raw) { return nil }
        switch raw {
        case let value as NSNumber where isJSONBoolean(value):
            return value.boolValue
        case let value as String:
            switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        default:
            return nil
        }
    }

    static func intValue(_ raw: Any?) -> Int? {
        if isAbsentOrNull(raw) || isJSONBoolean(raw) { return nil }
        switch raw {
        case let value as Int:
            return value
        case let value as NSNumber:
            let double = value.doubleValue
            guard double.isFinite, double.rounded() == double else { return nil }
            return value.intValue
        case let value as String:
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    static func doubleValue(_ raw: Any?) -> Double? {
        if isAbsentOrNull(raw) || isJSONBoolean(raw) { return nil }
        switch raw {
        case let value as Double:
            return value
        case let value as Int:
            return Double(value)
        case let value as NSNumber:
            return value.doubleValue
        case let value as String:
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    static func stringValue(_ raw: Any?) -> String? {
        if isAbsentOrNull(raw) || isJSONBoolean(raw) { return nil }
        switch raw {
        case let value as String:
            return value
        case let value as NSNumber:
            return value.stringValue
        default:
            return nil
        }
    }

    static func uuidValue(_ raw: Any?) -> UUID? {
        guard let string = stringValue(raw)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty
        else { return nil }
        return UUID(uuidString: string)
    }

    /// Prefers `applyToTemplate`; falls back to legacy `saveToTemplate`; otherwise `false`.
    static func applyToTemplate(from dictionary: [String: Any]) -> Bool {
        if dictionary.keys.contains("applyToTemplate") {
            return boolValue(dictionary["applyToTemplate"]) ?? false
        }
        if dictionary.keys.contains("saveToTemplate") {
            return boolValue(dictionary["saveToTemplate"]) ?? false
        }
        return false
    }
}
