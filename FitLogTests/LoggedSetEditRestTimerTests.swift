//
//  LoggedSetEditRestTimerTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct LoggedSetEditRestTimerTests {
    @Test func loggingNewSet_startsRestTimer() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session

        let logged = fixture.vm.logSet(
            exerciseIndex: 0,
            weight: 135,
            reps: 8,
            restTime: 90
        )

        #expect(logged)
        #expect(fixture.vm.remainingRestTime == 90)
        #expect(fixture.vm.restEndsAt != nil)
        #expect(fixture.vm.isRestCountdownActive)
    }

    @Test func editingLoggedSet_doesNotStartOrResetRestTimer() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session

        #expect(
            fixture.vm.logSet(
                exerciseIndex: 0,
                weight: 135,
                reps: 8,
                restTime: 90
            )
        )
        let endsAt = try #require(fixture.vm.restEndsAt)
        let remaining = fixture.vm.remainingRestTime

        fixture.vm.updateSet(exerciseIndex: 0, setIndex: 0, weight: 145, reps: 6)

        #expect(fixture.vm.currentSession?.exerciseLogs[0].loggedSets[0].weight == 145)
        #expect(fixture.vm.currentSession?.exerciseLogs[0].loggedSets[0].reps == 6)
        #expect(fixture.vm.restEndsAt == endsAt)
        #expect(fixture.vm.remainingRestTime <= remaining)
        #expect(fixture.vm.remainingRestTime > 0)
        #expect(fixture.vm.isRestCountdownActive)
    }

    @Test func editingLoggedSet_doesNotStartRestWhenIdle() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        #expect(
            fixture.vm.logSet(
                exerciseIndex: 0,
                weight: 135,
                reps: 8,
                restTime: 90
            )
        )
        fixture.vm.cancelRestTimer()
        #expect(fixture.vm.remainingRestTime == 0)
        #expect(fixture.vm.restEndsAt == nil)

        fixture.vm.updateSet(exerciseIndex: 0, setIndex: 0, weight: 155, reps: 5)

        #expect(fixture.vm.remainingRestTime == 0)
        #expect(fixture.vm.restEndsAt == nil)
        #expect(!fixture.vm.isRestCountdownActive)
    }

    private struct Fixture {
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
    }

    private func makeFixture() throws -> Fixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let exerciseId = UUID()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [])],
            activeExerciseIds: [exerciseId]
        )
        return Fixture(vm: vm, session: session)
    }
}
