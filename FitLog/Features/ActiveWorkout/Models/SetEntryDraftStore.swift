//
//  SetEntryDraftStore.swift
//  FitLog
//
//  Encapsulates per-exercise-log inline draft state for the workout pull-up sheet
//  (replaces parallel UUID-keyed @State dictionaries on the view).
//

import Foundation
import Observation

/// Per-session inline quick-log drafts keyed by `ExerciseLog.id`.
@MainActor
@Observable
final class SetEntryDraftStore {
    var weightByLogId: [UUID: Double] = [:]
    var repsByLogId: [UUID: Int] = [:]
    var weightTextByLogId: [UUID: String] = [:]
    var repsTextByLogId: [UUID: String] = [:]
    var initializedLogIds: Set<UUID> = []
    var bodyweightModeLogIds: Set<UUID> = []
    var bodyweightAddedByLogId: [UUID: Double] = [:]
    var bodyweightAssistedByLogId: [UUID: Double] = [:]
    var bodyweightAddedTextByLogId: [UUID: String] = [:]
    var bodyweightAssistedTextByLogId: [UUID: String] = [:]
    var rpeByLogId: [UUID: Double] = [:]
    var rpeExpandedLogIds: Set<UUID> = []
    /// Inline quick-log set type (defaults to working when absent).
    var setTypeByLogId: [UUID: ExerciseSetType] = [:]
    /// Logs whose set type was chosen on the badge or chip bar, including Working.
    var explicitSetTypeLogIds: Set<UUID> = []
    /// Setup chosen for the next set (grip, seat, attachment). Sticky across logs on purpose:
    /// the machine keeps its setting until the user changes it.
    var configurationByLogId: [UUID: [String: String]] = [:]
    var leftWeightByLogId: [UUID: Double] = [:]
    var leftRepsByLogId: [UUID: Int] = [:]
    var rightWeightByLogId: [UUID: Double] = [:]
    var rightRepsByLogId: [UUID: Int] = [:]
    var leftWeightTextByLogId: [UUID: String] = [:]
    var leftRepsTextByLogId: [UUID: String] = [:]
    var rightWeightTextByLogId: [UUID: String] = [:]
    var rightRepsTextByLogId: [UUID: String] = [:]

    /// Captures every inline field `clear(logId:)` removes so a warm-up Apply can put the working draft back.
    struct Snapshot: Equatable {
        var logId: UUID
        var weight: Double?
        var reps: Int?
        var weightText: String?
        var repsText: String?
        var initialized: Bool
        var bodyweightMode: Bool
        var bodyweightAdded: Double?
        var bodyweightAssisted: Double?
        var bodyweightAddedText: String?
        var bodyweightAssistedText: String?
        var rpe: Double?
        var rpeExpanded: Bool
        var setType: ExerciseSetType?
        var explicitSetType: Bool
        var configuration: [String: String]?
        var leftWeight: Double?
        var leftReps: Int?
        var rightWeight: Double?
        var rightReps: Int?
        var leftWeightText: String?
        var leftRepsText: String?
        var rightWeightText: String?
        var rightRepsText: String?
    }

    func snapshot(logId: UUID) -> Snapshot {
        Snapshot(
            logId: logId,
            weight: weightByLogId[logId],
            reps: repsByLogId[logId],
            weightText: weightTextByLogId[logId],
            repsText: repsTextByLogId[logId],
            initialized: initializedLogIds.contains(logId),
            bodyweightMode: bodyweightModeLogIds.contains(logId),
            bodyweightAdded: bodyweightAddedByLogId[logId],
            bodyweightAssisted: bodyweightAssistedByLogId[logId],
            bodyweightAddedText: bodyweightAddedTextByLogId[logId],
            bodyweightAssistedText: bodyweightAssistedTextByLogId[logId],
            rpe: rpeByLogId[logId],
            rpeExpanded: rpeExpandedLogIds.contains(logId),
            setType: setTypeByLogId[logId],
            explicitSetType: explicitSetTypeLogIds.contains(logId),
            configuration: configurationByLogId[logId],
            leftWeight: leftWeightByLogId[logId],
            leftReps: leftRepsByLogId[logId],
            rightWeight: rightWeightByLogId[logId],
            rightReps: rightRepsByLogId[logId],
            leftWeightText: leftWeightTextByLogId[logId],
            leftRepsText: leftRepsTextByLogId[logId],
            rightWeightText: rightWeightTextByLogId[logId],
            rightRepsText: rightRepsTextByLogId[logId]
        )
    }

    func restore(_ snapshot: Snapshot) {
        let logId = snapshot.logId
        weightByLogId[logId] = snapshot.weight
        repsByLogId[logId] = snapshot.reps
        weightTextByLogId[logId] = snapshot.weightText
        repsTextByLogId[logId] = snapshot.repsText
        if snapshot.initialized {
            initializedLogIds.insert(logId)
        } else {
            initializedLogIds.remove(logId)
        }
        if snapshot.bodyweightMode {
            bodyweightModeLogIds.insert(logId)
        } else {
            bodyweightModeLogIds.remove(logId)
        }
        bodyweightAddedByLogId[logId] = snapshot.bodyweightAdded
        bodyweightAssistedByLogId[logId] = snapshot.bodyweightAssisted
        bodyweightAddedTextByLogId[logId] = snapshot.bodyweightAddedText
        bodyweightAssistedTextByLogId[logId] = snapshot.bodyweightAssistedText
        rpeByLogId[logId] = snapshot.rpe
        if snapshot.rpeExpanded {
            rpeExpandedLogIds.insert(logId)
        } else {
            rpeExpandedLogIds.remove(logId)
        }
        setTypeByLogId[logId] = snapshot.setType
        if snapshot.explicitSetType {
            explicitSetTypeLogIds.insert(logId)
        } else {
            explicitSetTypeLogIds.remove(logId)
        }
        configurationByLogId[logId] = snapshot.configuration
        leftWeightByLogId[logId] = snapshot.leftWeight
        leftRepsByLogId[logId] = snapshot.leftReps
        rightWeightByLogId[logId] = snapshot.rightWeight
        rightRepsByLogId[logId] = snapshot.rightReps
        leftWeightTextByLogId[logId] = snapshot.leftWeightText
        leftRepsTextByLogId[logId] = snapshot.leftRepsText
        rightWeightTextByLogId[logId] = snapshot.rightWeightText
        rightRepsTextByLogId[logId] = snapshot.rightRepsText
    }

    func clear(logId: UUID) {
        weightByLogId.removeValue(forKey: logId)
        repsByLogId.removeValue(forKey: logId)
        weightTextByLogId.removeValue(forKey: logId)
        repsTextByLogId.removeValue(forKey: logId)
        initializedLogIds.remove(logId)
        rpeByLogId.removeValue(forKey: logId)
        rpeExpandedLogIds.remove(logId)
        bodyweightModeLogIds.remove(logId)
        bodyweightAddedByLogId.removeValue(forKey: logId)
        bodyweightAssistedByLogId.removeValue(forKey: logId)
        bodyweightAddedTextByLogId.removeValue(forKey: logId)
        bodyweightAssistedTextByLogId.removeValue(forKey: logId)
        setTypeByLogId.removeValue(forKey: logId)
        explicitSetTypeLogIds.remove(logId)
        configurationByLogId.removeValue(forKey: logId)
        leftWeightByLogId.removeValue(forKey: logId)
        leftRepsByLogId.removeValue(forKey: logId)
        rightWeightByLogId.removeValue(forKey: logId)
        rightRepsByLogId.removeValue(forKey: logId)
        leftWeightTextByLogId.removeValue(forKey: logId)
        leftRepsTextByLogId.removeValue(forKey: logId)
        rightWeightTextByLogId.removeValue(forKey: logId)
        rightRepsTextByLogId.removeValue(forKey: logId)
    }
}
