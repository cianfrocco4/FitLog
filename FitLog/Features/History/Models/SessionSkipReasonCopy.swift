//
//  SessionSkipReasonCopy.swift
//  FitLog
//
//  Skip / early-end captions for finish and History. Reasons stay in the
//  on-device UserDefaults store from #229; this only formats them.
//

import Foundation

enum SessionSkipReasonCopy {
    /// Per-exercise History caption. Nil when this log has no skip record.
    static func exerciseLine(
        log: ExerciseLog,
        sessionID: UUID,
        records: [ExerciseSkipRecord]
    ) -> String? {
        guard let record = record(for: log, sessionID: sessionID, records: records) else {
            return nil
        }
        return exerciseLine(record: record, exerciseName: nil)
    }

    /// Session-level footnote for History rows and the finish hero.
    /// One record includes the exercise name when `name` resolves; many records
    /// collapse to counts.
    static func sessionLine(
        session: WorkoutSession,
        records: [ExerciseSkipRecord]
    ) -> String? {
        let matches = records
            .filter { $0.sessionID == session.id }
            .sorted { $0.recordedAt < $1.recordedAt }
        guard !matches.isEmpty else { return nil }

        if matches.count == 1, let record = matches.first {
            let name = exerciseName(for: record, in: session)
            return exerciseLine(record: record, exerciseName: name)
        }

        let skipped = matches.filter { !$0.endedEarly && $0.loggedSetCount == 0 }.count
        let endedEarly = matches.count - skipped
        switch (skipped, endedEarly) {
        case (let skip, 0) where skip > 0:
            return skip == 1 ? "1 skipped" : "\(skip) skipped"
        case (0, let early) where early > 0:
            return early == 1 ? "1 ended early" : "\(early) ended early"
        default:
            return "\(skipped) skipped · \(endedEarly) ended early"
        }
    }

    static func record(
        for log: ExerciseLog,
        sessionID: UUID,
        records: [ExerciseSkipRecord]
    ) -> ExerciseSkipRecord? {
        let exerciseID = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId
        let rowID = log.workoutExercise.id
        let matches = records.filter { record in
            guard record.sessionID == sessionID else { return false }
            if record.workoutExerciseRowID == rowID { return true }
            if let exerciseID { return record.exerciseID == exerciseID }
            return false
        }
        return matches.max(by: { $0.recordedAt < $1.recordedAt })
    }

    static func exerciseLine(record: ExerciseSkipRecord, exerciseName: String?) -> String {
        let reason = record.reason.displayTitle
        let name = trimmedName(exerciseName)
        if isEndedEarly(record) {
            if let name {
                return "Ended \(name) early · \(reason)"
            }
            return "Ended early · \(reason)"
        }
        if let name {
            return "Skipped \(name) · \(reason)"
        }
        return "Skipped · \(reason)"
    }

    private static func isEndedEarly(_ record: ExerciseSkipRecord) -> Bool {
        record.endedEarly || record.loggedSetCount > 0
    }

    private static func exerciseName(
        for record: ExerciseSkipRecord,
        in session: WorkoutSession
    ) -> String? {
        if let log = session.exerciseLogs.first(where: { $0.workoutExercise.id == record.workoutExerciseRowID }) {
            return name(for: log)
        }
        if let log = session.exerciseLogs.first(where: {
            ($0.workoutExercise.exerciseId ?? $0.workoutExercise.snapshot?.exerciseId) == record.exerciseID
        }) {
            return name(for: log)
        }
        return nil
    }

    private static func name(for log: ExerciseLog) -> String? {
        if let snapshotName = log.workoutExercise.snapshot?.nameAtTimeOfLog {
            let trimmed = trimmedName(snapshotName)
            if trimmed != nil { return trimmed }
        }
        return trimmedName(log.workoutExercise.slotLabel)
    }

    private static func trimmedName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
