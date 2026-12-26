//
//  ExerciseSkipReasonTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
struct ExerciseSkipReasonTests {
    @Test func oneTapReasonsRoundTripInIsolatedStore() throws {
        let suite = "fitlog.tests.skipReasons.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsExerciseSkipReasonStore(defaults: defaults)
        let sessionID = UUID()
        let exerciseID = UUID()
        for reason in ExerciseSkipReason.allCases {
            try store.append(
                ExerciseSkipRecord(
                    sessionID: sessionID,
                    exerciseID: exerciseID,
                    workoutExerciseRowID: UUID(),
                    reason: reason,
                    endedEarly: true,
                    loggedSetCount: 1
                )
            )
        }

        let records = store.loadRecords()
        #expect(records.count == 1)
        #expect(records.first?.reason == .other)
        #expect(ExerciseSkipReason.allCases.map(\.displayTitle) == [
            "Pain / limitation",
            "Equipment busy",
            "Time",
            "Other",
        ])
    }

    @Test func corruptSkipPayloadReturnsEmpty() {
        let suite = "fitlog.tests.skipReasons.corrupt.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("nope".utf8), forKey: UserDefaultsExerciseSkipReasonStore.storageKey)
        let store = UserDefaultsExerciseSkipReasonStore(defaults: defaults)
        #expect(store.loadEnvelope() == .empty)
    }

    @Test @MainActor func eraseAllAppDataClearsSkipReasons() throws {
        let defaults = UserDefaults.standard
        let record = ExerciseSkipRecord(
            sessionID: UUID(),
            exerciseID: UUID(),
            workoutExerciseRowID: UUID(),
            reason: .painLimitation,
            endedEarly: true,
            loggedSetCount: 1
        )
        try UserDefaultsExerciseSkipReasonStore().append(record)
        #expect(defaults.data(forKey: UserDefaultsExerciseSkipReasonStore.storageKey) != nil)

        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(defaults.data(forKey: UserDefaultsExerciseSkipReasonStore.storageKey) == nil)
        #expect(UserDefaultsExerciseSkipReasonStore().loadRecords().isEmpty)
    }

    @Test func painSkipPreservesPriorProgressionBaseline() {
        let exercise = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "Flat barbell bench press",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let baseline = completedSession(exercise: exercise, daysAgo: 4, weight: 135, reps: 10, sets: 3)
        let interrupted = completedSession(exercise: exercise, daysAgo: 1, weight: 95, reps: 5, sets: 1)
        let painRecord = ExerciseSkipRecord(
            sessionID: interrupted.id,
            exerciseID: exercise.id,
            workoutExerciseRowID: interrupted.exerciseLogs[0].workoutExercise.id,
            reason: .painLimitation,
            endedEarly: true,
            loggedSetCount: 1
        )

        let unfiltered = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: [interrupted, baseline],
            skipRecords: []
        )
        #expect(unfiltered.first?.topWeightLb == 95)

        let filtered = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: [interrupted, baseline],
            skipRecords: [painRecord]
        )
        #expect(filtered.count == 1)
        #expect(filtered.first?.topWeightLb == 135)

        let lastSets = ProgressionAdvisor.lastWorkingSets(
            forExerciseId: exercise.id,
            from: [interrupted, baseline],
            skipRecords: [painRecord]
        )
        #expect(lastSets.map(\.weight).max() == 135)

        let now = Date()
        let preserved = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: exercise,
                targetRepRange: 8...12,
                recentSessions: filtered,
                displayUnit: .pounds,
                now: now
            )
        )
        let resetLike = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: exercise,
                targetRepRange: 8...12,
                recentSessions: unfiltered,
                displayUnit: .pounds,
                now: now
            )
        )
        #expect(preserved.targetWeightLb >= 135)
        #expect(resetLike.targetWeightLb < preserved.targetWeightLb)
        #expect(preserved.kind != .holdOrReduce || preserved.targetWeightLb >= 135)
    }

    @Test func equipmentBusySkipDoesNotHideLoggedBaseline() {
        let exercise = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "Flat barbell bench press",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let session = completedSession(exercise: exercise, daysAgo: 1, weight: 115, reps: 8, sets: 2)
        let record = ExerciseSkipRecord(
            sessionID: session.id,
            exerciseID: exercise.id,
            workoutExerciseRowID: session.exerciseLogs[0].workoutExercise.id,
            reason: .equipmentBusy,
            endedEarly: true,
            loggedSetCount: 2
        )
        let snapshots = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: [session],
            skipRecords: [record]
        )
        #expect(snapshots.first?.topWeightLb == 115)
        #expect(record.reason.preservesProgressionBaseline == false)
        #expect(ExerciseSkipReason.painLimitation.preservesProgressionBaseline)
    }

    @Test func skipCopyStaysNonMedicalAndOffersLimitationUpdate() {
        #expect(ExerciseSkipReasonCopy.addOrUpdateLimitation == "Add or update a limitation")
        #expect(ExerciseSkipReasonCopy.disclaimer.localizedCaseInsensitiveContains("not medical advice"))
        #expect(ExerciseSkipReasonCopy.painFollowUpDetail.localizedCaseInsensitiveContains("progression"))
        let lowered = (
            ExerciseSkipReasonCopy.sheetTitle
                + ExerciseSkipReasonCopy.painFollowUpDetail
                + ExerciseSkipReason.painLimitation.displayTitle
        ).lowercased()
        #expect(!lowered.contains("diagnos"))
        #expect(!lowered.contains("treatment"))
        #expect(!lowered.contains("rehab"))
    }

    private func completedSession(
        exercise: Exercise,
        daysAgo: Int,
        weight: Double,
        reps: Int,
        sets: Int
    ) -> WorkoutSession {
        let start = Date().addingTimeInterval(TimeInterval(-daysAgo * 24 * 3600))
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise, recommendedReps: "8-12")
        let logged = (0..<sets).map { index in
            LoggedSet(
                id: UUID(),
                weight: weight,
                reps: reps,
                restTime: 90,
                timestamp: start.addingTimeInterval(TimeInterval(index * 120)),
                setType: .working
            )
        }
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: logged)
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(3_000),
            exerciseLogs: [log]
        )
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitLogMigrationPlan.self,
            configurations: config
        )
    }
}
