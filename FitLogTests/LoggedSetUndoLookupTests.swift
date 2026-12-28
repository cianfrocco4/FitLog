//
//  LoggedSetUndoLookupTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct LoggedSetUndoLookupTests {
    @Test func lookup_findsSetAfterWarmupInsertShiftsIndexes() {
        let first = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: Date(),
            setType: .working
        )
        let warmup = LoggedSet(
            id: UUID(),
            weight: 45,
            reps: 10,
            restTime: 60,
            timestamp: Date(),
            setType: .warmup
        )
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let before = [
            ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [first])
        ]
        #expect(LoggedSetUndoLookup.location(of: first.id, in: before)?.setIndex == 0)

        let after = [
            ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [warmup, first])
        ]
        let location = LoggedSetUndoLookup.location(of: first.id, in: after)
        #expect(location?.exerciseIndex == 0)
        #expect(location?.setIndex == 1)
        #expect(LoggedSetUndoLookup.location(of: UUID(), in: after) == nil)
    }
}
