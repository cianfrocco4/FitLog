//
//  RoutineSharingTests.swift
//  FitLogTests
//
//  Round-trip sharing, fail-closed validation, mapping memory, limitations,
//  and no-overwrite confirmation for issue #171.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("Routine and program sharing", .serialized)
@MainActor
struct RoutineSharingTests {

    @Test func jsonRoundTripPreservesRoutineStructure() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let press = catalogExercise("Overhead Barbell Press")
        var workout = makeWorkout(
            name: "Push A",
            exercises: [
                (bench, 3, "8-12", 90, 135),
                (press, 3, "8-10", 75, nil)
            ]
        )
        let sidecar = isolatedSidecar()
        let group = UUID()
        sidecar.save(
            [
                RoutineSupersetAssignment(exerciseIndex: 0, groupId: group, orderInGroup: 0, kind: "superset"),
                RoutineSupersetAssignment(exerciseIndex: 1, groupId: group, orderInGroup: 1, kind: "superset")
            ],
            forWorkoutID: workout.id
        )

        let exported = RoutineSharingExportService.exportRoutine(
            workout,
            library: [bench, press],
            sidecar: sidecar
        )
        let data = try RoutineSharingCodec.encode(exported)
        let decoded = try RoutineSharingCodec.decode(data)

        #expect(decoded.schemaVersion == 1)
        #expect(decoded.kind == .routine)
        #expect(decoded.name == "Push A")
        #expect(decoded.weeks.count == 1)
        #expect(decoded.weeks[0].days.count == 1)
        #expect(decoded.weeks[0].days[0].exercises.map(\.name) == ["Barbell Bench Press", "Overhead Barbell Press"])
        #expect(decoded.weeks[0].days[0].exercises.map(\.sets) == [3, 3])
        #expect(decoded.weeks[0].days[0].exercises.map(\.reps) == ["8-12", "8-10"])
        #expect(decoded.weeks[0].days[0].exercises[0].weight == 135)
        #expect(decoded.weeks[0].days[0].exercises[0].supersetGroup == "A")
        #expect(decoded.weeks[0].days[0].exercises[1].supersetGroup == "A")
        #expect(decoded.weeks[0].days[0].exercises[0].restSeconds == 90)

        let preview = RoutineSharingImportService.preview(
            document: decoded,
            library: [bench, press],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench, press],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        #expect(plan.workouts.count == 1)
        #expect(plan.workouts[0].name == "Push A")
        #expect(plan.workouts[0].exercises.count == 2)
        #expect(plan.workouts[0].exercises.map(\.recommendedSets) == [3, 3])
        #expect(plan.workouts[0].exercises.map(\.recommendedReps) == ["8-12", "8-10"])
        #expect(plan.workouts[0].exercises[0].configurationFields.contains(RoutineSharingExportService.weightConfigKey))
        #expect(Double(plan.workouts[0].exercises[0].recommendedConfigBySet.first?[RoutineSharingExportService.weightConfigKey] ?? "") == 135)
        #expect(plan.supersetsByWorkoutID[plan.workouts[0].id]?.count == 2)
        #expect(plan.supersetsByWorkoutID[plan.workouts[0].id]?.first?.workoutExerciseID == plan.workouts[0].exercises[0].id)
        workout = plan.workouts[0]
        #expect(workout.exercises[0].defaultRestTime == 90)
        let prefills = RoutineSharingExportService.prefilledSets(from: workout.exercises[0])
        #expect(prefills.count == 3)
        #expect(prefills[0].weight == 135)
    }

    @Test func shareLinkRoundTripPreservesProgramWeeksDaysAndSupersets() throws {
        let squat = catalogExercise("Back Squat (High Bar)")
        let document = RoutineSharingDocument(
            schemaVersion: 1,
            kind: .program,
            name: "Upper Lower",
            exportedAt: nil,
            sessionsPerWeek: 2,
            weeks: [
                RoutineSharingWeek(
                    weekIndex: 1,
                    name: "Week 1",
                    days: [
                        RoutineSharingDay(
                            name: "Lower A",
                            exercises: [
                                RoutineSharingExercise(
                                    name: squat.name,
                                    sets: 4,
                                    reps: "5",
                                    weight: 225,
                                    weightUnit: .lb,
                                    restSeconds: 180,
                                    supersetGroup: "A",
                                    supersetOrder: 0
                                ),
                                RoutineSharingExercise(
                                    name: "Walking Lunges",
                                    sets: 3,
                                    reps: "10",
                                    restSeconds: 90,
                                    supersetGroup: "A",
                                    supersetOrder: 1
                                )
                            ]
                        ),
                        RoutineSharingDay(
                            name: "Upper A",
                            exercises: [
                                RoutineSharingExercise(name: "Barbell Bench Press", sets: 4, reps: "6", restSeconds: 150)
                            ]
                        )
                    ]
                ),
                RoutineSharingWeek(
                    weekIndex: 2,
                    name: "Week 2",
                    days: [
                        RoutineSharingDay(
                            name: "Lower B",
                            exercises: [
                                RoutineSharingExercise(name: squat.name, sets: 5, reps: "3", restSeconds: 180)
                            ]
                        )
                    ]
                )
            ]
        )

        let url = try RoutineShareLinkCodec.makeURL(for: document)
        #expect(url.scheme == "carbide")
        #expect(url.host == "import")
        let decoded = try RoutineShareLinkCodec.document(from: url)
        #expect(decoded.name == "Upper Lower")
        #expect(decoded.kind == .program)
        #expect(decoded.weeks.count == 2)
        #expect(decoded.weeks[0].days.map(\.name) == ["Lower A", "Upper A"])
        #expect(decoded.weeks[1].days.map(\.name) == ["Lower B"])
        #expect(decoded.weeks[0].days[0].exercises.map(\.sets) == [4, 3])
        #expect(decoded.weeks[0].days[0].exercises.map(\.reps) == ["5", "10"])
        #expect(decoded.weeks[0].days[0].exercises[0].supersetGroup == "A")
        #expect(decoded.weeks[0].days[0].exercises[1].supersetOrder == 1)
        #expect(decoded.sessionsPerWeek == 2)
    }

    @Test func malformedUnsupportedAndOversizedInputsImportNothing() throws {
        let dm = try makeDataManager()
        let workoutCount = dm.userWorkouts.count
        let exerciseCount = dm.globalExercises.count

        #expect(throws: RoutineSharingError.malformedJSON) {
            try RoutineSharingCodec.decode(Data("not-json".utf8))
        }
        #expect(throws: RoutineSharingError.unsupportedSchemaVersion(99)) {
            try RoutineSharingCodec.decode(
                Data(#"{"schemaVersion":99,"kind":"routine","name":"X","weeks":[{"weekIndex":1,"days":[{"name":"X","exercises":[{"name":"Squat","sets":3,"reps":"5"}]}]}]}"#.utf8)
            )
        }
        #expect(throws: RoutineSharingError.emptyStructure) {
            try RoutineSharingCodec.decode(
                Data(#"{"schemaVersion":1,"kind":"routine","name":"Empty","weeks":[]}"#.utf8)
            )
        }
        #expect(throws: RoutineSharingError.corruptShareLink) {
            try RoutineShareLinkCodec.document(fromPayload: "z.%%%")
        }
        let oversized = "j." + String(repeating: "A", count: RoutineShareLinkCodec.maxEncodedPayloadLength)
        #expect(throws: RoutineSharingError.oversizedShareLink) {
            try RoutineShareLinkCodec.document(fromPayload: oversized)
        }

        let coordinator = RoutineSharingImportCoordinator(
            remapStore: isolatedRemapStore(),
            sidecarStore: isolatedSidecar()
        )
        coordinator.loadJSON(
            Data("{".utf8),
            library: dm.globalExercises,
            limitations: [],
            existingWorkoutNames: dm.userWorkouts.map(\.name),
            existingProgramName: nil
        )
        #expect(coordinator.preview == nil)
        #expect(coordinator.errorMessage != nil)
        #expect(dm.userWorkouts.count == workoutCount)
        #expect(dm.globalExercises.count == exerciseCount)
        #expect(dm.dynamicProgramState == nil)
    }

    @Test func mappingGroupsAndMemoryReuse() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let store = isolatedRemapStore()
        let document = sampleRoutine(
            exercises: [
                RoutineSharingExercise(name: "Barbell Bench Press", sets: 3, reps: "8"),
                RoutineSharingExercise(name: "Bench Press (Barbell)", sets: 3, reps: "8"),
                RoutineSharingExercise(name: "Zercher Carry Special", sets: 3, reps: "10")
            ]
        )
        let preview = RoutineSharingImportService.preview(
            document: document,
            library: [bench],
            remapStore: store
        )
        #expect(preview.mappingRows.contains { $0.importedName == "Barbell Bench Press" && $0.group == .matched })
        #expect(preview.mappingRows.contains { $0.group == .suggested || $0.group == .unmatched })
        #expect(preview.unmatchedMappingRows.contains { $0.importedName == "Zercher Carry Special" } || preview.suggestedMappingRows.contains { $0.importedName == "Zercher Carry Special" })

        let unmatched = try #require(preview.mappingRows.first { $0.importedName == "Zercher Carry Special" })
        store.save([
            CSVExerciseRemapRecord(
                importedNameKey: unmatched.importedNameKey,
                importedDisplayName: unmatched.importedName,
                kind: .library,
                libraryExerciseID: bench.id,
                libraryExerciseName: bench.name,
                customDisplayName: nil
            )
        ])
        let remembered = RoutineSharingImportService.preview(
            document: document,
            library: [bench],
            remapStore: store
        )
        let rememberedRow = try #require(remembered.mappingRows.first { $0.importedName == "Zercher Carry Special" })
        #expect(rememberedRow.group == .matched)
        #expect(rememberedRow.isRemembered)
        #expect(rememberedRow.decision == .link(exerciseID: bench.id, displayName: bench.name))
    }

    @Test func remapPersistsToMappingMemoryOnlyAfterConfirm() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let store = isolatedRemapStore()
        let sidecar = isolatedSidecar()
        let coordinator = RoutineSharingImportCoordinator(remapStore: store, sidecarStore: sidecar)
        let document = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Zercher Carry Special", sets: 3, reps: "8")]
        )
        coordinator.loadJSON(
            try RoutineSharingCodec.encode(document),
            library: [bench],
            limitations: [],
            existingWorkoutNames: [],
            existingProgramName: nil
        )
        let row = try #require(coordinator.preview?.mappingRows.first)
        coordinator.remap(row, to: bench)
        coordinator.refreshPreview(
            library: [bench],
            limitations: [],
            existingWorkoutNames: [],
            existingProgramName: nil
        )
        #expect(store.allRecords().isEmpty)

        let plan = try coordinator.makeCommitPlan(library: [bench], existingWorkoutNames: [])
        coordinator.persistConfirmedSideEffects(plan: plan, library: [bench])
        let saved = try #require(store.record(forImportedName: "Zercher Carry Special"))
        #expect(saved.libraryExerciseID == bench.id)
    }

    @Test func limitationConflictIsFlaggedInPreview() throws {
        let squat = catalogExercise("Back Squat (High Bar)")
        let document = sampleRoutine(
            exercises: [RoutineSharingExercise(name: squat.name, sets: 3, reps: "5")]
        )
        let limitation = TrainingLimitation(region: .knee, mode: .avoid)
        let preview = RoutineSharingImportService.preview(
            document: document,
            library: [squat],
            remapStore: isolatedRemapStore(),
            limitations: [limitation]
        )
        #expect(!preview.limitationFlags.isEmpty)
        #expect(preview.limitationFlags.contains { $0.exerciseName == squat.name && $0.mode == "avoid" })
    }

    @Test func existingRoutineIsNotOverwrittenWithoutConfirmation() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let existing = makeWorkout(name: "Push A", exercises: [(bench, 3, "8-12", 90, nil)])
        let preview = RoutineSharingImportService.preview(
            document: sampleRoutine(
                name: "Push A",
                exercises: [RoutineSharingExercise(name: bench.name, sets: 4, reps: "6")]
            ),
            library: [bench],
            remapStore: isolatedRemapStore(),
            existingWorkoutNames: [existing.name]
        )
        #expect(preview.requiresNameCollisionConfirmation)
        #expect(throws: RoutineSharingError.nameCollisionNeedsConfirmation) {
            try RoutineSharingCommitPlanner.plan(
                preview: preview,
                library: [bench],
                existingWorkoutNames: [existing.name],
                collisionResolution: nil
            )
        }
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: [existing.name],
            collisionResolution: .createAsNew
        )
        #expect(plan.workouts.count == 1)
        #expect(plan.workouts[0].id != existing.id)
        #expect(plan.workouts[0].name != existing.name)
        #expect(plan.workouts[0].exercises[0].recommendedSets == 4)
    }

    @Test func startedImportedWorkoutKeepsLimitationMatchAndSupersets() throws {
        let squat = catalogExercise("Back Squat (High Bar)")
        let preview = RoutineSharingImportService.preview(
            document: sampleRoutine(
                exercises: [
                    RoutineSharingExercise(name: squat.name, sets: 3, reps: "5", supersetGroup: "A", supersetOrder: 0),
                    RoutineSharingExercise(name: "Walking Lunges", sets: 3, reps: "10", supersetGroup: "A", supersetOrder: 1)
                ]
            ),
            library: [squat],
            remapStore: isolatedRemapStore(),
            limitations: [TrainingLimitation(region: .knee, mode: .avoid)]
        )
        #expect(!preview.limitationFlags.isEmpty)
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [squat],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        let sidecar = isolatedSidecar()
        let workout = try #require(plan.workouts.first)
        sidecar.save(plan.supersetsByWorkoutID[workout.id] ?? [], forWorkoutID: workout.id)

        var session = WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: Date(),
            exerciseLogs: workout.exercises.map { ExerciseLog(id: UUID(), workoutExercise: $0, loggedSets: []) }
        )
        sidecar.apply(to: &session, libraryWorkoutID: workout.id)
        #expect(session.exerciseLogs[0].supersetTag != nil)
        #expect(session.exerciseLogs[0].supersetTag?.groupId == session.exerciseLogs[1].supersetTag?.groupId)

        let match = LimitationExerciseMatcher.match(
            exercise: squat,
            limitations: [TrainingLimitation(region: .knee, mode: .avoid)]
        )
        #expect(match == .avoid(regions: [.knee]))
    }

    @Test func importedTargetsPrefillOnlyUntilHistoryAndIgnoreWarmupCursor() throws {
        let dm = try makeDataManager()
        let bench = catalogExercise("Barbell Bench Press")
        let preview = RoutineSharingImportService.preview(
            document: sampleRoutine(
                exercises: [
                    RoutineSharingExercise(
                        name: bench.name,
                        sets: 3,
                        reps: "8-12",
                        weight: 135,
                        weightUnit: .lb,
                        restSeconds: 90
                    )
                ]
            ),
            library: [bench],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        let workout = try #require(plan.workouts.first)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        defer { vm.cancelWorkout() }

        vm.startWorkout(workout)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.count == 3)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 135)
        #expect(vm.logSet(exerciseIndex: 0, weight: 95, reps: 8, restTime: 60, setType: .warmup))
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetCursor == 0)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 135)
        #expect(vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 90))
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetCursor == 1)
        vm.stopWorkout()

        vm.startWorkout(workout)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.isEmpty == true)
    }

    @Test func importedTargetsPrefillDespiteUnrelatedExerciseHistory() throws {
        let dm = try makeDataManager()
        let bench = catalogExercise("Barbell Bench Press")
        let prior = makeWorkout(
            name: "Old Push",
            exercises: [(bench, 3, "8-12", 90, nil)]
        )
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        defer { vm.cancelWorkout() }

        vm.startWorkout(prior)
        #expect(vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 90))
        vm.stopWorkout()

        let imported = try importedBenchWorkout(library: bench, weight: 135)
        vm.startWorkout(imported)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.count == 3)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 135)
    }

    @Test func importedProgramDayKeepsItsOwnTargetAfterEarlierDay() throws {
        let dm = try makeDataManager()
        let bench = catalogExercise("Barbell Bench Press")
        let preview = RoutineSharingImportService.preview(
            document: RoutineSharingDocument(
                schemaVersion: 1,
                kind: .program,
                name: "Bench Block",
                exportedAt: nil,
                sessionsPerWeek: 2,
                weeks: [
                    RoutineSharingWeek(
                        weekIndex: 1,
                        name: "Week 1",
                        days: [
                            RoutineSharingDay(
                                name: "Day 1",
                                exercises: [
                                    RoutineSharingExercise(
                                        name: bench.name,
                                        sets: 3,
                                        reps: "8-12",
                                        weight: 135,
                                        weightUnit: .lb
                                    )
                                ]
                            ),
                            RoutineSharingDay(
                                name: "Day 2",
                                exercises: [
                                    RoutineSharingExercise(
                                        name: bench.name,
                                        sets: 3,
                                        reps: "5",
                                        weight: 155,
                                        weightUnit: .lb
                                    )
                                ]
                            )
                        ]
                    )
                ]
            ),
            library: [bench],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        #expect(plan.workouts.count == 2)
        let day1 = plan.workouts[0]
        let day2 = plan.workouts[1]
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        defer { vm.cancelWorkout() }

        vm.startWorkout(day1)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 135)
        #expect(vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90))
        vm.stopWorkout()

        vm.startWorkout(day2)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.count == 3)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 155)
    }

    @Test func warmupOnlyImportedSessionStillPrefillsNextStart() throws {
        let dm = try makeDataManager()
        let bench = catalogExercise("Barbell Bench Press")
        let workout = try importedBenchWorkout(library: bench, weight: 135)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        defer { vm.cancelWorkout() }

        vm.startWorkout(workout)
        #expect(vm.logSet(exerciseIndex: 0, weight: 95, reps: 8, restTime: 60, setType: .warmup))
        vm.stopWorkout()

        vm.startWorkout(workout)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.count == 3)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 135)
    }

    @Test func customWeightSetupFieldDoesNotSeedImportedPrefills() {
        var row = WorkoutExercise(
            id: UUID(),
            exercise: catalogExercise("Barbell Bench Press"),
            recommendedSets: 3,
            recommendedReps: "8-12"
        )
        row.configurationFields = ["Weight"]
        row.recommendedConfigBySet = Array(repeating: ["Weight": "135"], count: 3)
        #expect(RoutineSharingExportService.prefilledSets(from: row).isEmpty)
        #expect(!RoutineSharingExportService.isImportedWeightTarget(from: row))
        #expect(!RoutineSharingExportService.isImportedTargetField("Weight", in: row))
        #expect(!RoutineSharingExportService.isImportedTargetField("Weight unit", in: row))
    }

    @Test func exportOmitsInvalidStoredWeightsSoSharingStillWorks() throws {
        let bench = catalogExercise("Barbell Bench Press")
        var workout = makeWorkout(
            name: "Push A",
            exercises: [(bench, 3, "8-12", 90, nil)]
        )
        workout.exercises[0].recommendedConfigBySet = Array(
            repeating: [
                RoutineSharingExportService.weightConfigKey: "-5",
                RoutineSharingExportService.weightUnitConfigKey: "lb"
            ],
            count: 3
        )
        let exported = RoutineSharingExportService.exportRoutine(
            workout,
            library: [bench],
            sidecar: isolatedSidecar()
        )
        #expect(exported.weeks[0].days[0].exercises[0].weight == nil)
        let data = try RoutineSharingCodec.encode(exported)
        let decoded = try RoutineSharingCodec.decode(data)
        #expect(decoded.name == "Push A")
        #expect(decoded.weeks[0].days[0].exercises[0].weight == nil)

        let invalidImport = sampleRoutine(
            exercises: [RoutineSharingExercise(name: bench.name, sets: 3, reps: "8-12", weight: 10_001, weightUnit: .lb)]
        )
        #expect(throws: RoutineSharingError.invalidStructure("“\(bench.name)” has an invalid target weight.")) {
            try RoutineSharingCodec.encode(invalidImport)
        }
    }

    @Test func importedWeightTargetFieldsStayOutOfSetup() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let workout = try importedBenchWorkout(library: bench, weight: 135)
        let row = try #require(workout.exercises.first)
        #expect(RoutineSharingExportService.isImportedWeightTarget(from: row))
        #expect(RoutineSharingExportService.isImportedTargetField("Weight", in: row))
        #expect(RoutineSharingExportService.isImportedTargetField("Weight unit", in: row))
        #expect(!RoutineSharingExportService.isImportedTargetField("Grip", in: row))
    }

    @Test func programExportKeepsSeparateSupersetsDistinct() throws {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()
        let slots = [
            SplitBuilderEditableSlot(
                id: a,
                label: "Bench",
                targetMuscleNames: [],
                sets: 3,
                reps: "8",
                grouping: ExerciseGrouping(kind: .superset, partnerSlotIds: [b])
            ),
            SplitBuilderEditableSlot(
                id: b,
                label: "Row",
                targetMuscleNames: [],
                sets: 3,
                reps: "8",
                grouping: ExerciseGrouping(kind: .superset, partnerSlotIds: [a])
            ),
            SplitBuilderEditableSlot(
                id: c,
                label: "Curl",
                targetMuscleNames: [],
                sets: 3,
                reps: "10",
                grouping: ExerciseGrouping(kind: .superset, partnerSlotIds: [d])
            ),
            SplitBuilderEditableSlot(
                id: d,
                label: "Pushdown",
                targetMuscleNames: [],
                sets: 3,
                reps: "10",
                grouping: ExerciseGrouping(kind: .superset, partnerSlotIds: [c])
            )
        ]
        let program = DynamicProgram(
            name: "Two supersets",
            blocks: [
                ProgramBlock(
                    name: "Week 1",
                    focus: BlockFocus(kind: .general),
                    durationWeeks: 1,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(dayName: "Upper", focus: "Upper", slots: slots)
                    ]
                )
            ],
            defaultSessionsPerWeek: 1
        )
        let exported = RoutineSharingExportService.exportDynamicProgram(
            program,
            workoutsByTemplateID: [:],
            library: []
        )
        let groups = exported.weeks[0].days[0].exercises.map(\.supersetGroup)
        #expect(groups == ["A", "A", "B", "B"])
        #expect(exported.weeks[0].days[0].exercises.map(\.supersetOrder) == [0, 1, 0, 1])
    }

    @Test func importingProgramWhileAnotherIsActiveRequiresAnExplicitChoice() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let document = sampleProgram(name: "Imported Block", exercise: bench)
        let preview = RoutineSharingImportService.preview(
            document: document,
            library: [bench],
            remapStore: isolatedRemapStore(),
            existingProgramName: "Current Block"
        )
        #expect(preview.requiresActiveProgramChoice)
        #expect(preview.activeProgramName == "Current Block")
        #expect(!preview.requiresNameCollisionConfirmation)
        #expect(throws: RoutineSharingError.activeProgramChoiceRequired) {
            try RoutineSharingCommitPlanner.plan(
                preview: preview,
                library: [bench],
                existingWorkoutNames: [],
                collisionResolution: nil
            )
        }
    }

    @Test func replacingActiveProgramSavesImportedProgramState() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let dm = try makeDataManager()
        dm.setDynamicProgramState(
            DynamicProgramState(
                program: DynamicProgram(name: "Current Block", blocks: [], defaultSessionsPerWeek: 3),
                anchorDate: Date()
            )
        )
        let preview = RoutineSharingImportService.preview(
            document: sampleProgram(name: "Imported Block", exercise: bench),
            library: [bench],
            remapStore: isolatedRemapStore(),
            existingProgramName: dm.dynamicProgramState?.program.name
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: dm.userWorkouts.map(\.name),
            collisionResolution: nil,
            programImportMode: .replaceActiveProgram
        )
        #expect(plan.program?.name == "Imported Block")
        #expect(!plan.workouts.isEmpty)
        var workouts = dm.userWorkouts
        var exercises = dm.globalExercises
        RoutineSharingCommitApplier.apply(plan, workouts: &workouts, exercises: &exercises)
        dm.userWorkouts = workouts
        if let state = RoutineSharingCommitApplier.programState(from: plan) {
            dm.setDynamicProgramState(state)
        }
        #expect(dm.dynamicProgramState?.program.name == "Imported Block")
        #expect(dm.userWorkouts.contains { $0.name == "Day 1" })
    }

    @Test func importingWorkoutsOnlyKeepsTheActiveProgram() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let dm = try makeDataManager()
        let active = DynamicProgramState(
            program: DynamicProgram(name: "Current Block", blocks: [], defaultSessionsPerWeek: 3),
            anchorDate: Date()
        )
        dm.setDynamicProgramState(active)
        let preview = RoutineSharingImportService.preview(
            document: sampleProgram(name: "Current Block", exercise: bench),
            library: [bench],
            remapStore: isolatedRemapStore(),
            existingProgramName: dm.dynamicProgramState?.program.name
        )
        #expect(preview.requiresActiveProgramChoice)
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: dm.userWorkouts.map(\.name),
            collisionResolution: nil,
            programImportMode: .importWorkoutsOnly
        )
        #expect(plan.program == nil)
        #expect(plan.workouts.contains { $0.name == "Day 1" })
        var workouts = dm.userWorkouts
        var exercises = dm.globalExercises
        RoutineSharingCommitApplier.apply(plan, workouts: &workouts, exercises: &exercises)
        dm.userWorkouts = workouts
        if let state = RoutineSharingCommitApplier.programState(from: plan) {
            dm.setDynamicProgramState(state)
        }
        #expect(dm.dynamicProgramState?.program.name == "Current Block")
        #expect(dm.dynamicProgramState?.program.id == active.program.id)
        #expect(dm.userWorkouts.contains { $0.name == "Day 1" })
    }

    @Test func oversizedJSONFileIsRejectedBeforeDecode() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("oversized-routine-\(UUID().uuidString).json")
        let payload = Data(repeating: 0x61, count: RoutineSharingCodec.maxFileJSONBytes + 1)
        try payload.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: RoutineSharingError.oversizedFile) {
            try RoutineSharingCodec.data(fromFile: url)
        }
        #expect(throws: RoutineSharingError.oversizedFile) {
            try RoutineSharingCodec.decode(payload)
        }
    }

    @Test func invalidTargetWeightsAreRejected() throws {
        let negative = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Bench", sets: 3, reps: "8", weight: -5, weightUnit: .lb)]
        )
        #expect(throws: RoutineSharingError.invalidStructure("“Bench” has an invalid target weight.")) {
            try RoutineSharingCodec.validate(negative)
        }
        let extremePounds = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Bench", sets: 3, reps: "8", weight: 10_001, weightUnit: .lb)]
        )
        #expect(throws: RoutineSharingError.invalidStructure("“Bench” has an invalid target weight.")) {
            try RoutineSharingCodec.validate(extremePounds)
        }
        let extremeKilograms = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Bench", sets: 3, reps: "8", weight: 5_001, weightUnit: .kg)]
        )
        #expect(throws: RoutineSharingError.invalidStructure("“Bench” has an invalid target weight.")) {
            try RoutineSharingCodec.validate(extremeKilograms)
        }
        var infinite = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Bench", sets: 3, reps: "8", weight: 135, weightUnit: .lb)]
        )
        infinite.weeks[0].days[0].exercises[0].weight = .infinity
        #expect(throws: RoutineSharingError.invalidStructure("“Bench” has an invalid target weight.")) {
            try RoutineSharingCodec.validate(infinite)
        }
        var nan = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Bench", sets: 3, reps: "8", weight: 135, weightUnit: .lb)]
        )
        nan.weeks[0].days[0].exercises[0].weight = .nan
        #expect(throws: RoutineSharingError.invalidStructure("“Bench” has an invalid target weight.")) {
            try RoutineSharingCodec.validate(nan)
        }
    }

    @Test func jsonFileLargerThanShareLinkLimitStillDecodes() throws {
        var exercises: [RoutineSharingExercise] = []
        for index in 0..<200 {
            exercises.append(
                RoutineSharingExercise(
                    name: "Exercise \(index) \(String(repeating: "n", count: 80))",
                    sets: 3,
                    reps: "8-12",
                    restSeconds: 90,
                    notes: String(repeating: "note-", count: 40)
                )
            )
        }
        let document = RoutineSharingDocument(
            schemaVersion: 1,
            kind: .program,
            name: "Long program",
            exportedAt: nil,
            sessionsPerWeek: 1,
            weeks: [
                RoutineSharingWeek(
                    weekIndex: 1,
                    name: "Week 1",
                    days: [RoutineSharingDay(name: "Day 1", exercises: exercises)]
                )
            ]
        )
        let data = try RoutineSharingCodec.encode(document)
        #expect(data.count > RoutineSharingCodec.maxJSONBytes)
        let decoded = try RoutineSharingCodec.decode(data)
        #expect(decoded.weeks[0].days[0].exercises.count == 200)
    }

    @Test func duplicateWeekIndexesStaySeparateAfterValidation() throws {
        let json = """
        {"schemaVersion":1,"kind":"program","name":"Dup","weeks":[
          {"weekIndex":1,"name":"A","days":[{"name":"Day A","exercises":[{"name":"Squat","sets":3,"reps":"5"}]}]},
          {"weekIndex":1,"name":"B","days":[{"name":"Day B","exercises":[{"name":"Bench","sets":3,"reps":"5"}]}]}
        ]}
        """
        let decoded = try RoutineSharingCodec.decode(json: json)
        #expect(decoded.weeks.map(\.weekIndex) == [1, 2])
        #expect(decoded.weeks.map(\.name) == ["A", "B"])
        let preview = RoutineSharingImportService.preview(
            document: decoded,
            library: [],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        #expect(plan.program?.blocks.count == 2)
    }

    @Test func loadingANewDocumentClearsMappingOverrides() throws {
        let bench = catalogExercise("Barbell Bench Press")
        let coordinator = RoutineSharingImportCoordinator(
            remapStore: isolatedRemapStore(),
            sidecarStore: isolatedSidecar()
        )
        let first = sampleRoutine(
            exercises: [RoutineSharingExercise(name: "Zercher Carry Special", sets: 3, reps: "8")]
        )
        coordinator.loadJSON(
            try RoutineSharingCodec.encode(first),
            library: [bench],
            limitations: [],
            existingWorkoutNames: [],
            existingProgramName: nil
        )
        let row = try #require(coordinator.preview?.mappingRows.first)
        coordinator.remap(row, to: bench)
        #expect(!coordinator.mappingOverrides.isEmpty)

        coordinator.loadJSON(
            try RoutineSharingCodec.encode(first),
            library: [bench],
            limitations: [],
            existingWorkoutNames: [],
            existingProgramName: nil
        )
        #expect(coordinator.mappingOverrides.isEmpty)
        #expect(coordinator.preview?.mappingRows.first?.isRemembered != true)
    }

    @Test func importedCircuitKeepsCircuitKindAndFollowsExerciseIdentity() throws {
        let preview = RoutineSharingImportService.preview(
            document: sampleRoutine(
                exercises: [
                    RoutineSharingExercise(name: "A", sets: 3, reps: "8", supersetGroup: "circuit", supersetOrder: 0),
                    RoutineSharingExercise(name: "B", sets: 3, reps: "8", supersetGroup: "circuit", supersetOrder: 1),
                    RoutineSharingExercise(name: "C", sets: 3, reps: "8", supersetGroup: "circuit", supersetOrder: 2)
                ]
            ),
            library: [],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        let workout = try #require(plan.workouts.first)
        let assignments = try #require(plan.supersetsByWorkoutID[workout.id])
        #expect(assignments.allSatisfy { $0.kind == "circuit" })
        #expect(Set(assignments.compactMap(\.workoutExerciseID)) == Set(workout.exercises.map(\.id)))

        let sidecar = isolatedSidecar()
        sidecar.save(assignments, forWorkoutID: workout.id)
        var reversed = workout
        reversed.exercises.reverse()
        var session = WorkoutSession(
            id: UUID(),
            workout: reversed,
            startTime: Date(),
            exerciseLogs: reversed.exercises.map { ExerciseLog(id: UUID(), workoutExercise: $0, loggedSets: []) }
        )
        sidecar.apply(to: &session, libraryWorkoutID: workout.id)
        #expect(session.exerciseLogs[0].workoutExercise.id == workout.exercises[2].id)
        #expect(session.exerciseLogs[0].supersetTag?.orderInGroup == 2)
        #expect(session.exerciseLogs[2].supersetTag?.orderInGroup == 0)
        #expect(session.exerciseLogs[0].supersetTag?.kind == "circuit")
    }

    // MARK: - Fixtures

    private func importedBenchWorkout(library bench: Exercise, weight: Double) throws -> Workout {
        let preview = RoutineSharingImportService.preview(
            document: sampleRoutine(
                exercises: [
                    RoutineSharingExercise(
                        name: bench.name,
                        sets: 3,
                        reps: "8-12",
                        weight: weight,
                        weightUnit: .lb,
                        restSeconds: 90
                    )
                ]
            ),
            library: [bench],
            remapStore: isolatedRemapStore()
        )
        let plan = try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: [bench],
            existingWorkoutNames: [],
            collisionResolution: nil
        )
        return try #require(plan.workouts.first)
    }

    private func sampleProgram(name: String, exercise: Exercise) -> RoutineSharingDocument {
        RoutineSharingDocument(
            schemaVersion: 1,
            kind: .program,
            name: name,
            exportedAt: nil,
            sessionsPerWeek: 1,
            weeks: [
                RoutineSharingWeek(
                    weekIndex: 1,
                    name: "Week 1",
                    days: [
                        RoutineSharingDay(
                            name: "Day 1",
                            exercises: [RoutineSharingExercise(name: exercise.name, sets: 3, reps: "8")]
                        )
                    ]
                )
            ]
        )
    }

    private func sampleRoutine(
        name: String = "Imported Push",
        exercises: [RoutineSharingExercise]
    ) -> RoutineSharingDocument {
        RoutineSharingDocument(
            schemaVersion: 1,
            kind: .routine,
            name: name,
            exportedAt: nil,
            sessionsPerWeek: 1,
            weeks: [
                RoutineSharingWeek(
                    weekIndex: 1,
                    name: "Week 1",
                    days: [RoutineSharingDay(name: name, exercises: exercises)]
                )
            ]
        )
    }

    private func makeWorkout(
        name: String,
        exercises: [(Exercise, Int, String, Int, Double?)]
    ) -> Workout {
        let rows: [WorkoutExercise] = exercises.map { item in
            var row = WorkoutExercise(
                id: UUID(),
                exercise: item.0,
                defaultRestTime: item.3,
                recommendedSets: item.1,
                recommendedReps: item.2
            )
            if let weight = item.4 {
                row.recommendedConfigBySet = Array(
                    repeating: [
                        RoutineSharingExportService.weightConfigKey: String(weight),
                        RoutineSharingExportService.weightUnitConfigKey: "lb"
                    ],
                    count: item.1
                )
            }
            return row
        }
        return Workout(id: UUID(), name: name, exercises: rows)
    }

    private func catalogExercise(_ name: String) -> Exercise {
        if let match = StrengthExerciseSeed.allExercises().first(where: { $0.name == name }) {
            return match
        }
        return Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.other])
    }

    private func isolatedRemapStore() -> UserDefaultsCSVExerciseRemapStore {
        let suite = "fitlog.tests.routine.remap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return UserDefaultsCSVExerciseRemapStore(defaults: defaults)
    }

    private func isolatedSidecar() -> UserDefaultsRoutineSupersetSidecarStore {
        let suite = "fitlog.tests.routine.superset.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return UserDefaultsRoutineSupersetSidecarStore(defaults: defaults)
    }

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }
}
