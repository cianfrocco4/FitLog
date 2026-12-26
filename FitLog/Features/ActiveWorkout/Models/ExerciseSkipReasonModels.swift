//
//  ExerciseSkipReasonModels.swift
//  FitLog
//
//  Local 1-tap skip / early-end reasons. UserDefaults JSON only.
//

import Foundation

enum ExerciseSkipReason: String, Codable, CaseIterable, Sendable, Identifiable {
    case painLimitation = "pain_limitation"
    case equipmentBusy = "equipment_busy"
    case time
    case other

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .painLimitation: return "Pain / limitation"
        case .equipmentBusy: return "Equipment busy"
        case .time: return "Time"
        case .other: return "Other"
        }
    }

    var accessibilityHint: String {
        switch self {
        case .painLimitation:
            return "Saves Pain / limitation and keeps prior progression. You can add or update a training limitation next."
        case .equipmentBusy:
            return "Saves Equipment busy and continues"
        case .time:
            return "Saves Time and continues"
        case .other:
            return "Saves Other and continues"
        }
    }

    /// Pain / limitation skips must not become the next progression baseline.
    var preservesProgressionBaseline: Bool {
        self == .painLimitation
    }
}

enum ExerciseSkipReasonCopy {
    static let sheetTitle = "Why skip or end early?"
    static let sheetDetail = "Optional. Carbide stores this on device only."
    static let continueWithoutReason = "Continue without a reason"
    static let addOrUpdateLimitation = "Add or update a limitation"
    static let painFollowUpDetail =
        "Prior progression stays in place. You can add or update a training limitation if you want matching exercises kept conservative."
    static let disclaimer = LimitationCopy.preferencesFooter
    static let done = "Done"
}

struct ExerciseSkipRecord: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var sessionID: UUID
    var exerciseID: UUID
    var workoutExerciseRowID: UUID
    var reason: ExerciseSkipReason
    var endedEarly: Bool
    var loggedSetCount: Int
    var recordedAt: Date

    init(
        id: UUID = UUID(),
        sessionID: UUID,
        exerciseID: UUID,
        workoutExerciseRowID: UUID,
        reason: ExerciseSkipReason,
        endedEarly: Bool,
        loggedSetCount: Int,
        recordedAt: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.exerciseID = exerciseID
        self.workoutExerciseRowID = workoutExerciseRowID
        self.reason = reason
        self.endedEarly = endedEarly
        self.loggedSetCount = loggedSetCount
        self.recordedAt = recordedAt
    }
}

struct ExerciseSkipReasonEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var records: [ExerciseSkipRecord]

    static let empty = ExerciseSkipReasonEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        records: []
    )

    init(schemaVersion: Int = currentSchemaVersion, records: [ExerciseSkipRecord]) {
        self.schemaVersion = schemaVersion
        self.records = records
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        records = (try? container.decode([ExerciseSkipRecord].self, forKey: .records)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, records
    }
}

enum ExerciseSkipProgressionFilter {
    static func excludesFromProgression(
        sessionID: UUID,
        exerciseID: UUID,
        records: [ExerciseSkipRecord]
    ) -> Bool {
        records.contains { record in
            record.sessionID == sessionID
                && record.exerciseID == exerciseID
                && record.reason.preservesProgressionBaseline
        }
    }
}
