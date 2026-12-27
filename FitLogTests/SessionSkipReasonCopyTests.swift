//
//  SessionSkipReasonCopyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct SessionSkipReasonCopyTests {
    @Test func exerciseLine_skipWithoutSets() {
        let log = exerciseLog(name: "Bench Press", sets: 0)
        let record = skipRecord(
            sessionID: sessionID,
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .equipmentBusy,
            endedEarly: false,
            loggedSetCount: 0
        )
        #expect(
            SessionSkipReasonCopy.exerciseLine(
                log: log,
                sessionID: sessionID,
                records: [record]
            ) == "Skipped · Equipment busy"
        )
    }

    @Test func exerciseLine_endedEarlyWithSets() {
        let log = exerciseLog(name: "Overhead Press", sets: 2)
        let record = skipRecord(
            sessionID: sessionID,
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .time,
            endedEarly: true,
            loggedSetCount: 2
        )
        #expect(
            SessionSkipReasonCopy.exerciseLine(
                log: log,
                sessionID: sessionID,
                records: [record]
            ) == "Ended early · Time"
        )
    }

    @Test func exerciseLine_prefersLatestRecordForTheRow() {
        let log = exerciseLog(name: "Bench Press", sets: 0)
        let older = skipRecord(
            sessionID: sessionID,
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .other,
            endedEarly: false,
            loggedSetCount: 0,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let newer = skipRecord(
            sessionID: sessionID,
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .painLimitation,
            endedEarly: false,
            loggedSetCount: 0,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_100)
        )
        #expect(
            SessionSkipReasonCopy.exerciseLine(
                log: log,
                sessionID: sessionID,
                records: [older, newer]
            ) == "Skipped · Pain / limitation"
        )
    }

    @Test func exerciseLine_ignoresOtherSessionsAndExercises() {
        let log = exerciseLog(name: "Bench Press", sets: 0)
        let otherSession = skipRecord(
            sessionID: UUID(),
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .time,
            endedEarly: false,
            loggedSetCount: 0
        )
        let otherExercise = skipRecord(
            sessionID: sessionID,
            exerciseID: UUID(),
            rowID: UUID(),
            reason: .equipmentBusy,
            endedEarly: false,
            loggedSetCount: 0
        )
        #expect(
            SessionSkipReasonCopy.exerciseLine(
                log: log,
                sessionID: sessionID,
                records: [otherSession, otherExercise]
            ) == nil
        )
    }

    @Test func sessionLine_singleSkipIncludesExerciseName() {
        let log = exerciseLog(name: "Bench Press", sets: 0)
        let session = completedSession(logs: [log])
        let record = skipRecord(
            sessionID: session.id,
            exerciseID: benchID,
            rowID: log.workoutExercise.id,
            reason: .equipmentBusy,
            endedEarly: false,
            loggedSetCount: 0
        )
        #expect(
            SessionSkipReasonCopy.sessionLine(session: session, records: [record])
                == "Skipped Bench Press · Equipment busy"
        )
    }

    @Test func sessionLine_collapsesMultipleRecords() {
        let bench = exerciseLog(name: "Bench Press", sets: 0, exerciseID: benchID)
        let curl = exerciseLog(name: "Curl", sets: 1, exerciseID: curlID)
        let session = completedSession(logs: [bench, curl])
        let skip = skipRecord(
            sessionID: session.id,
            exerciseID: benchID,
            rowID: bench.workoutExercise.id,
            reason: .equipmentBusy,
            endedEarly: false,
            loggedSetCount: 0
        )
        let early = skipRecord(
            sessionID: session.id,
            exerciseID: curlID,
            rowID: curl.workoutExercise.id,
            reason: .time,
            endedEarly: true,
            loggedSetCount: 1
        )
        #expect(
            SessionSkipReasonCopy.sessionLine(session: session, records: [skip, early])
                == "1 skipped · 1 ended early"
        )
    }

    @Test func sessionLine_nilWhenSessionHasNoSkipRecords() {
        let session = completedSession(logs: [exerciseLog(name: "Bench Press", sets: 3)])
        #expect(SessionSkipReasonCopy.sessionLine(session: session, records: []) == nil)
    }

    @Test func sessionLine_twoSkipsUseCountCopy() {
        let bench = exerciseLog(name: "Bench Press", sets: 0, exerciseID: benchID)
        let curl = exerciseLog(name: "Curl", sets: 0, exerciseID: curlID)
        let session = completedSession(logs: [bench, curl])
        let records = [
            skipRecord(
                sessionID: session.id,
                exerciseID: benchID,
                rowID: bench.workoutExercise.id,
                reason: .equipmentBusy,
                endedEarly: false,
                loggedSetCount: 0
            ),
            skipRecord(
                sessionID: session.id,
                exerciseID: curlID,
                rowID: curl.workoutExercise.id,
                reason: .other,
                endedEarly: false,
                loggedSetCount: 0
            ),
        ]
        #expect(SessionSkipReasonCopy.sessionLine(session: session, records: records) == "2 skipped")
    }

    // MARK: - Fixtures

    private let sessionID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let benchID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let curlID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!

    private func skipRecord(
        sessionID: UUID,
        exerciseID: UUID,
        rowID: UUID,
        reason: ExerciseSkipReason,
        endedEarly: Bool,
        loggedSetCount: Int,
        recordedAt: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> ExerciseSkipRecord {
        ExerciseSkipRecord(
            sessionID: sessionID,
            exerciseID: exerciseID,
            workoutExerciseRowID: rowID,
            reason: reason,
            endedEarly: endedEarly,
            loggedSetCount: loggedSetCount,
            recordedAt: recordedAt
        )
    }

    private func exerciseLog(
        name: String,
        sets: Int,
        exerciseID: UUID? = nil
    ) -> ExerciseLog {
        let id = exerciseID ?? benchID
        let row = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: id, nameAtTimeOfLog: name))
        )
        let logged: [LoggedSet] = (0..<sets).map { index in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: Date(timeIntervalSince1970: 1_700_000_000 + TimeInterval(index * 120)),
                setType: .working
            )
        }
        return ExerciseLog(id: UUID(), workoutExercise: row, loggedSets: logged)
    }

    private func completedSession(logs: [ExerciseLog]) -> WorkoutSession {
        WorkoutSession(
            id: sessionID,
            workout: Workout(id: UUID(), name: "Push A", exercises: logs.map(\.workoutExercise)),
            startTime: Date(timeIntervalSince1970: 1_700_000_000),
            endTime: Date(timeIntervalSince1970: 1_700_002_700),
            exerciseLogs: logs
        )
    }
}
