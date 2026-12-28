//
//  ExerciseSkipStatusPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct ExerciseSkipStatusPresentationTests {
    @Test func captions_distinguishSkipFromEarlyEnd() {
        #expect(
            ExerciseSkipStatusPresentation.caption(endedEarly: false, reason: .equipmentBusy)
                == "Skipped · Equipment busy"
        )
        #expect(
            ExerciseSkipStatusPresentation.caption(endedEarly: true, reason: .time)
                == "Ended early · Time"
        )
        #expect(
            ExerciseSkipStatusPresentation.accessibilityLabel(endedEarly: false, reason: .painLimitation)
                == "Skipped, Pain / limitation"
        )
        #expect(
            ExerciseSkipStatusPresentation.accessibilityLabel(endedEarly: true, reason: .other)
                == "Ended early, Other"
        )
    }

    @Test func status_requiresCompletedExerciseAndMatchingSessionRecord() {
        let sessionID = UUID()
        let exerciseID = UUID()
        let rowID = UUID()
        let record = ExerciseSkipRecord(
            sessionID: sessionID,
            exerciseID: exerciseID,
            workoutExerciseRowID: rowID,
            reason: .equipmentBusy,
            endedEarly: false,
            loggedSetCount: 0
        )

        #expect(
            ExerciseSkipStatusPresentation.status(
                sessionID: sessionID,
                exerciseID: exerciseID,
                workoutExerciseRowID: rowID,
                isCompleted: false,
                records: [record]
            ) == nil
        )
        #expect(
            ExerciseSkipStatusPresentation.status(
                sessionID: UUID(),
                exerciseID: exerciseID,
                workoutExerciseRowID: rowID,
                isCompleted: true,
                records: [record]
            ) == nil
        )

        let matched = ExerciseSkipStatusPresentation.status(
            sessionID: sessionID,
            exerciseID: exerciseID,
            workoutExerciseRowID: rowID,
            isCompleted: true,
            records: [record]
        )
        #expect(matched?.caption == "Skipped · Equipment busy")
        #expect(matched?.systemImage == "forward.end.fill")
    }

    @Test func status_matchesRowIdWhenExerciseIdDiffersAndPrefersLatestRecord() {
        let sessionID = UUID()
        let rowID = UUID()
        let earlier = ExerciseSkipRecord(
            sessionID: sessionID,
            exerciseID: UUID(),
            workoutExerciseRowID: rowID,
            reason: .other,
            endedEarly: false,
            loggedSetCount: 0
        )
        let later = ExerciseSkipRecord(
            sessionID: sessionID,
            exerciseID: UUID(),
            workoutExerciseRowID: rowID,
            reason: .time,
            endedEarly: true,
            loggedSetCount: 2
        )

        let matched = ExerciseSkipStatusPresentation.status(
            sessionID: sessionID,
            exerciseID: UUID(),
            workoutExerciseRowID: rowID,
            isCompleted: true,
            records: [earlier, later]
        )
        #expect(matched?.caption == "Ended early · Time")
        #expect(matched?.systemImage == "clock.fill")
    }
}
