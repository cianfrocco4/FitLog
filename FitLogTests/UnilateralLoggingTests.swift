//
//  UnilateralLoggingTests.swift
//  FitLogTests
//
//  V6 sidecar round-trips, backup restore, per-side PRs / Prev, and bilateral regressions.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct UnilateralLoggingTests {

    @Test func sidecarRoundTrip_preservesUnilateralFlagAndLeftRightSets() throws {
        let entry = UnilateralSetEntry(leftWeight: 40, leftReps: 10, rightWeight: 35, rightReps: 9)
        let set = LoggedSet(
            id: UUID(),
            weight: entry.representativeWeight,
            reps: entry.representativeReps,
            restTime: 90,
            timestamp: Date(timeIntervalSince1970: 1_700_300_000),
            setType: .working,
            unilateral: entry
        )
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Single-Arm Row"),
            loggedSets: [set],
            isUnilateral: true
        )

        let sd = SDExerciseLogV2.from(log, orderIndex: 0)
        let restored = try #require(sd.toDomain())
        #expect(restored.isUnilateral)
        #expect(restored.loggedSets.first?.unilateral == entry)
        #expect(restored.loggedSets.first?.weight == 40)
        #expect(restored.loggedSets.first?.reps == 10)

        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Pull", exercises: [log.workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_300_000),
            endTime: Date(timeIntervalSince1970: 1_700_301_000),
            exerciseLogs: [log]
        )
        context.insert(SDWorkoutSessionV2.from(session))
        try context.save()

        let fetched = try #require(try context.fetch(FetchDescriptor<SDWorkoutSessionV2>()).first?.toDomain())
        #expect(fetched.exerciseLogs[0].isUnilateral)
        #expect(fetched.exerciseLogs[0].loggedSets[0].unilateral == entry)
    }

    @Test func resolvingSlotToBilateral_stripsLeftoverSidePayloadsFromSetsAndPrefill() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let slotExercise = Exercise(
            id: UUID(),
            name: "Slot Placeholder",
            description: "",
            targetedMuscles: []
        )
        let bilateral = Exercise(
            id: UUID(),
            name: "Barbell Row",
            description: "",
            targetedMuscles: [.lats]
        )
        let rowId = UUID()
        let slotId = UUID()
        let row = WorkoutExercise(
            id: rowId,
            exercise: slotExercise,
            isSlotPlaceholder: true,
            templateSlotId: slotId,
            slotLabel: "Row"
        )
        vm.startWorkout(Workout(id: UUID(), name: "Pull", exercises: [row]))

        let leftover = makeUnilateralSet(left: 40, leftReps: 10, right: 35, rightReps: 9)
        var session = try #require(vm.currentSession)
        session.exerciseLogs[0].isUnilateral = true
        session.exerciseLogs[0].loggedSets = [leftover]
        session.exerciseLogs[0].prefilledSets = [leftover]
        vm.currentSession = session

        vm.resolveSlotPlaceholder(workoutExerciseId: rowId, exercise: bilateral)

        let resolved = try #require(vm.currentSession?.exerciseLogs.first)
        #expect(resolved.isUnilateral == false)
        #expect(resolved.loggedSets.first?.unilateral == nil)
        #expect(resolved.prefilledSets.first?.unilateral == nil)
        #expect(resolved.loggedSets.first?.weight == leftover.weight)
        #expect(resolved.prefilledSets.first?.reps == leftover.reps)
    }

    @Test func swappingResolvedSlotToBilateral_stripsPrefillSidePayloads() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let unilateral = Exercise(
            id: UUID(),
            name: "Single-Arm Row",
            description: "",
            targetedMuscles: [.lats],
            isUnilateral: true
        )
        let bilateral = Exercise(
            id: UUID(),
            name: "Barbell Row",
            description: "",
            targetedMuscles: [.lats]
        )
        let row = WorkoutExercise(id: UUID(), exercise: unilateral)
        vm.startWorkout(Workout(id: UUID(), name: "Pull", exercises: [row]))

        let leftover = makeUnilateralSet(left: 40, leftReps: 10, right: 35, rightReps: 9)
        var session = try #require(vm.currentSession)
        session.exerciseLogs[0].loggedSets = [leftover]
        session.exerciseLogs[0].prefilledSets = [leftover]
        vm.currentSession = session

        vm.resolveSlotPlaceholder(workoutExerciseId: row.id, exercise: bilateral)

        let resolved = try #require(vm.currentSession?.exerciseLogs.first)
        #expect(resolved.isUnilateral == false)
        #expect(resolved.loggedSets.isEmpty)
        #expect(resolved.prefilledSets.first?.unilateral == nil)
        #expect(resolved.workoutExercise.exerciseId == bilateral.id)
    }

    @Test func leftoverSideValues_doNotTurnABilateralLogUnilateral() throws {
        let entry = UnilateralSetEntry(leftWeight: 40, leftReps: 10, rightWeight: 35, rightReps: 9)
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Single-Arm Row"),
            loggedSets: [
                LoggedSet(
                    id: UUID(),
                    weight: entry.representativeWeight,
                    reps: entry.representativeReps,
                    restTime: 90,
                    timestamp: Date(timeIntervalSince1970: 1_700_300_000),
                    setType: .working,
                    unilateral: entry
                )
            ],
            isUnilateral: false
        )
        let restored = try #require(SDExerciseLogV2.from(log, orderIndex: 0).toDomain())
        #expect(restored.isUnilateral == false)
        #expect(restored.loggedSets.first?.unilateral == nil)
    }

    @Test func legacyBareWorkoutExerciseBlob_decodesAsBilateral() throws {
        let workoutExercise = sampleWorkoutExercise(name: "Bench Press")
        let sd = SDExerciseLogV2(
            logId: UUID(),
            orderIndex: 0,
            notes: "",
            sessionRestOverrideSeconds: nil,
            nameSnapshot: "Bench Press",
            slotLabelSnapshot: "",
            exerciseIdSnapshot: workoutExercise.exerciseId,
            workoutExerciseData: versionedEncode(workoutExercise)
        )
        sd.sets = [
            SDLoggedSetV2.from(
                LoggedSet(
                    id: UUID(),
                    weight: 135,
                    reps: 8,
                    restTime: 90,
                    timestamp: Date(timeIntervalSince1970: 1_700_000_000),
                    setType: .working
                ),
                orderIndex: 0
            )
        ]
        let decoded = try #require(SDExerciseLogV2.decodeWorkoutExercisePayload(sd.workoutExerciseData))
        #expect(decoded.isUnilateral == false)
        #expect(decoded.unilateralSets.isEmpty)
        let domain = try #require(sd.toDomain())
        #expect(domain.isUnilateral == false)
        #expect(domain.loggedSets[0].unilateral == nil)
        #expect(domain.loggedSets[0].weight == 135)
        #expect(domain.loggedSets[0].reps == 8)
    }

    @Test func exerciseLibrarySidecar_roundTripsUnilateralAndKeepsBilateralOptions() throws {
        let option = ExerciseConfigurationOption(name: "Grip", choices: ["Wide", "Narrow"])
        let bilateral = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            configurationOptions: [option]
        )
        let unilateral = Exercise(
            id: UUID(),
            name: "Single-Arm Row",
            description: "",
            targetedMuscles: [.lats],
            configurationOptions: [option],
            isUnilateral: true
        )

        let bilateralRow = SDExerciseV2.from(bilateral)
        let restoredBilateral = bilateralRow.toDomain()
        #expect(restoredBilateral.isUnilateral == false)
        #expect(restoredBilateral.configurationOptions == [option])

        let unilateralRow = SDExerciseV2.from(unilateral)
        let restoredUnilateral = unilateralRow.toDomain()
        #expect(restoredUnilateral.isUnilateral)
        #expect(restoredUnilateral.configurationOptions == [option])

        let legacyOptions = versionedEncode([option])
        let decodedLegacy = SDExerciseV2.decodeConfigurationPayload(legacyOptions)
        #expect(decodedLegacy.isUnilateral == false)
        #expect(decodedLegacy.options == [option])
    }

    @Test func jsonBackupRestore_preservesUnilateralFlagAndSideValues() throws {
        let exercise = Exercise(
            id: UUID(),
            name: "Split Squat",
            description: "",
            targetedMuscles: [.quads],
            isUnilateral: true
        )
        let entry = UnilateralSetEntry(leftWeight: 50, leftReps: 8, rightWeight: 45, rightReps: 8)
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: workoutExercise,
            loggedSets: [
                LoggedSet(
                    id: UUID(),
                    weight: entry.representativeWeight,
                    reps: entry.representativeReps,
                    restTime: 90,
                    timestamp: Date(timeIntervalSince1970: 1_700_400_000),
                    setType: .working,
                    unilateral: entry
                )
            ],
            isUnilateral: true
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Legs", exercises: [workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_400_000),
            endTime: Date(timeIntervalSince1970: 1_700_401_000),
            exerciseLogs: [log]
        )
        let snapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [exercise],
            workouts: [session.workout],
            sessions: [session],
            program: TrainingProgramState.empty(anchorDayKey: "2026-12-19"),
            displayNames: [:]
        )
        let data = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let imported = try DataTransferService.importSnapshot(from: data, format: .json)
        #expect(imported.exercises.first?.isUnilateral == true)
        #expect(imported.sessions.first?.exerciseLogs.first?.isUnilateral == true)
        #expect(imported.sessions.first?.exerciseLogs.first?.loggedSets.first?.unilateral == entry)
    }

    @Test func legacyJSONWithoutUnilateralKeys_decodesAsBilateral() throws {
        let exerciseJSON = """
        {"id":"\(UUID().uuidString)","name":"Bench","description":"","targetedMuscles":["Chest"],"isCustom":false,"configurationOptions":[],"exerciseRole":"Accessory"}
        """
        let exercise = try JSONDecoder().decode(Exercise.self, from: Data(exerciseJSON.utf8))
        #expect(exercise.isUnilateral == false)

        let workoutExercise = sampleWorkoutExercise(name: "Bench")
        let logJSON = """
        {"id":"\(UUID().uuidString)","workoutExercise":\(String(data: try JSONEncoder().encode(workoutExercise), encoding: .utf8)!),"loggedSets":[]}
        """
        let log = try JSONDecoder().decode(ExerciseLog.self, from: Data(logJSON.utf8))
        #expect(log.isUnilateral == false)
    }

    @Test func perSidePRs_doNotMixLeftAndRightAcrossSessions() {
        let exerciseId = UUID()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Single-Arm Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let first = completedSession(
            exercise: workoutExercise,
            at: 1_700_500_000,
            entry: UnilateralSetEntry(leftWeight: 40, leftReps: 8, rightWeight: 30, rightReps: 8)
        )
        let second = completedSession(
            exercise: workoutExercise,
            at: 1_700_600_000,
            entry: UnilateralSetEntry(leftWeight: 35, leftReps: 8, rightWeight: 45, rightReps: 8)
        )

        let left = UnilateralPersonalRecordDetector.bests(
            exerciseId: exerciseId,
            side: .left,
            sessions: [first, second]
        )
        let right = UnilateralPersonalRecordDetector.bests(
            exerciseId: exerciseId,
            side: .right,
            sessions: [first, second]
        )
        #expect(left.maxWeight == 40)
        #expect(right.maxWeight == 45)
        #expect(left.maxWeight != right.maxWeight)

        let beaten = UnilateralPersonalRecordDetector.kindsBeaten(
            entry: UnilateralSetEntry(leftWeight: 42, leftReps: 8, rightWeight: 30, rightReps: 8),
            side: .left,
            exerciseId: exerciseId,
            priorSessions: [first]
        )
        #expect(beaten.contains(.maxWeight))

        let rightUnchanged = UnilateralPersonalRecordDetector.kindsBeaten(
            entry: UnilateralSetEntry(leftWeight: 42, leftReps: 8, rightWeight: 30, rightReps: 8),
            side: .right,
            exerciseId: exerciseId,
            priorSessions: [first]
        )
        #expect(!rightUnchanged.contains(.maxWeight))
    }

    @Test func perSidePrev_usesMatchingUnilateralSet() {
        let previous = [
            makeUnilateralSet(left: 40, leftReps: 10, right: 35, rightReps: 10),
            makeUnilateralSet(left: 40, leftReps: 9, right: 35, rightReps: 8),
        ]
        let match = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: 1,
            currentSets: [previous[0]],
            previousSets: previous
        )
        #expect(match?.unilateral?.leftReps == 9)
        #expect(match?.unilateral?.rightReps == 8)
        let label = PreviousSetColumnLookup.compactLabel(for: match, unit: .pounds)
        #expect(label.contains("L "))
        #expect(label.contains("R "))
        #expect(label.contains("40"))
        #expect(label.contains("35"))
    }

    @Test func bilateralExercises_stayUnchangedWithoutSidecar() throws {
        let set = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 5,
            restTime: 180,
            timestamp: Date(timeIntervalSince1970: 1_700_700_000),
            setType: .working
        )
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Squat"),
            loggedSets: [set]
        )
        #expect(log.isUnilateral == false)
        #expect(set.unilateral == nil)
        #expect(set.totalVolumeLoad == 185 * 5)

        let sd = SDExerciseLogV2.from(log, orderIndex: 0)
        let restored = try #require(sd.toDomain())
        #expect(restored.isUnilateral == false)
        #expect(restored.loggedSets[0].unilateral == nil)
        #expect(restored.loggedSets[0].weight == 185)
        #expect(restored.loggedSets[0].reps == 5)
        #expect(PreviousSetColumnLookup.compactLabel(for: restored.loggedSets[0], unit: .pounds) == "185×5")

        let encodedExercise = try JSONEncoder().encode(
            Exercise(id: UUID(), name: "Squat", description: "", targetedMuscles: [.quads])
        )
        let json = String(data: encodedExercise, encoding: .utf8) ?? ""
        #expect(!json.contains("isUnilateral"))
    }

    @Test func representativeReps_usesTheSideThatHasWork() {
        let entry = UnilateralSetEntry(leftWeight: 80, leftReps: 0, rightWeight: 40, rightReps: 8)
        #expect(entry.representativeWeight == 40)
        #expect(entry.representativeReps == 8)
    }

    @Test func warmupUnilateralSet_doesNotCountTowardLoadPRs() {
        let set = LoggedSet(
            id: UUID(),
            weight: 20,
            reps: 8,
            restTime: 60,
            timestamp: Date(),
            setType: .warmup,
            unilateral: UnilateralSetEntry(leftWeight: 20, leftReps: 8, rightWeight: 20, rightReps: 8)
        )
        #expect(set.countsTowardLoadPRMetrics == false)
    }

    @Test func nativeCSV_roundTripsLeftRightColumns() throws {
        let exercise = Exercise(
            id: UUID(),
            name: "Single-Leg RDL",
            description: "",
            targetedMuscles: [.hamstrings],
            isUnilateral: true
        )
        let entry = UnilateralSetEntry(leftWeight: 60, leftReps: 8, rightWeight: 55, rightReps: 7)
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Hinge", exercises: [workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_800_000),
            endTime: Date(timeIntervalSince1970: 1_700_801_000),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: workoutExercise,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: entry.representativeWeight,
                            reps: entry.representativeReps,
                            restTime: 90,
                            timestamp: Date(timeIntervalSince1970: 1_700_800_100),
                            setType: .working,
                            unilateral: entry
                        )
                    ],
                    isUnilateral: true
                )
            ]
        )
        let snapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [exercise],
            workouts: [session.workout],
            sessions: [session],
            program: TrainingProgramState.empty(anchorDayKey: "2026-12-19"),
            displayNames: [:]
        )
        let csv = try DataTransferService.makeExportData(format: .csv, snapshot: snapshot)
        let text = String(data: csv, encoding: .utf8) ?? ""
        #expect(text.contains("leftWeight,leftReps,rightWeight,rightReps"))
        #expect(text.contains("60"))
        #expect(text.contains("55"))

        let imported = try DataTransferService.importSnapshot(from: csv, format: .csv)
        let importedSet = try #require(imported.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(imported.sessions.first?.exerciseLogs.first?.isUnilateral == true)
        #expect(importedSet.unilateral?.leftWeight == 60)
        #expect(importedSet.unilateral?.rightWeight == 55)
        #expect(importedSet.unilateral?.leftReps == 8)
        #expect(importedSet.unilateral?.rightReps == 7)
    }

    @Test func nativeCSV_keepsOneSidedUnilateralSet() throws {
        let exercise = Exercise(
            id: UUID(),
            name: "Single-Arm Curl",
            description: "",
            targetedMuscles: [.biceps],
            isUnilateral: true
        )
        let entry = UnilateralSetEntry(leftWeight: 50, leftReps: 0, rightWeight: 25, rightReps: 10)
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Arms", exercises: [workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_900_000),
            endTime: Date(timeIntervalSince1970: 1_700_901_000),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: workoutExercise,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: entry.representativeWeight,
                            reps: entry.representativeReps,
                            restTime: 60,
                            timestamp: Date(timeIntervalSince1970: 1_700_900_100),
                            setType: .working,
                            unilateral: entry
                        )
                    ],
                    isUnilateral: true
                )
            ]
        )
        let snapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [exercise],
            workouts: [session.workout],
            sessions: [session],
            program: TrainingProgramState.empty(anchorDayKey: "2026-12-19"),
            displayNames: [:]
        )
        let csv = try DataTransferService.makeExportData(format: .csv, snapshot: snapshot)
        let imported = try DataTransferService.importSnapshot(from: csv, format: .csv)
        let importedSet = try #require(imported.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(importedSet.unilateral?.leftReps == 0)
        #expect(importedSet.unilateral?.rightReps == 10)
        #expect(imported.exercises.first?.isUnilateral == true)
    }

    private func sampleWorkoutExercise(name: String) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: name)),
            recommendedSets: 3,
            recommendedReps: "8"
        )
    }

    private func makeUnilateralSet(left: Double, leftReps: Int, right: Double, rightReps: Int) -> LoggedSet {
        let entry = UnilateralSetEntry(leftWeight: left, leftReps: leftReps, rightWeight: right, rightReps: rightReps)
        return LoggedSet(
            id: UUID(),
            weight: entry.representativeWeight,
            reps: entry.representativeReps,
            restTime: 90,
            timestamp: Date(),
            setType: .working,
            unilateral: entry
        )
    }

    private func completedSession(
        exercise: WorkoutExercise,
        at timestamp: TimeInterval,
        entry: UnilateralSetEntry
    ) -> WorkoutSession {
        WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [exercise]),
            startTime: Date(timeIntervalSince1970: timestamp),
            endTime: Date(timeIntervalSince1970: timestamp + 1800),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: exercise,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: entry.representativeWeight,
                            reps: entry.representativeReps,
                            restTime: 90,
                            timestamp: Date(timeIntervalSince1970: timestamp + 60),
                            setType: .working,
                            unilateral: entry
                        )
                    ],
                    isUnilateral: true
                )
            ]
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
