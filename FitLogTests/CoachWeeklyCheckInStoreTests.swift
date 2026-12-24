//
//  CoachWeeklyCheckInStoreTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct CoachWeeklyCheckInStoreTests {
    @Test func dismiss_suppressesCurrentWeekAndNewWeekReenables() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)

        #expect(store.isSettled(weekKey: "2026-W52") == false)
        store.markDismissed(weekKey: "2026-W52")
        #expect(store.isSettled(weekKey: "2026-W52"))
        #expect(store.record(for: "2026-W52")?.status == .dismissed)
        #expect(store.isSettled(weekKey: "2026-W53") == false)
    }

    @Test func apply_persistsAppliedStatusForThatWeekOnly() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)

        store.markApplied(weekKey: "2026-W52")
        #expect(store.record(for: "2026-W52")?.status == .applied)
        #expect(store.isSettled(weekKey: "2026-W51") == false)
    }

    @Test func generatingCheckIn_doesNotWritePersistence() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)
        let input = CoachWeeklyCheckInInput.empty()
        _ = CoachWeeklyCheckInEngine.checkIn(for: input)
        #expect(defaults.data(forKey: UserDefaultsCoachWeeklyCheckInStore.storageKey) == nil)
        #expect(store.isSettled(weekKey: input.weekKey) == false)
    }

    @Test func applyEngine_doesNotMutateUntilApplyAndWritesProgramDay() {
        let exerciseId = UUID()
        let original = CoachActionMutableState(
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-24",
                    dayName: "Thu",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(
                            exerciseId: exerciseId,
                            exerciseName: "Bench Press",
                            sets: 3,
                            reps: "8-12"
                        )
                    ]
                )
            ]
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Nudge Bench Press target",
            detail: "Add one rep.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: exerciseId,
                    targetReps: 13,
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: "Bench Press: 3 × 8-12",
                afterSummary: "Bench Press: 3 × 13",
                compactPill: "Bench Press: 3 × 8-12 → 3 × 13"
            ),
            state: .ready,
            applyToTemplate: false
        )

        #expect(original.mesocycleDays[0].exercises[0].reps == "8-12")
        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(original.mesocycleDays[0].exercises[0].reps == "8-12")
        #expect(applied.mesocycleDays[0].exercises[0].reps == "13")
        #expect(applied.mesocycleDays[0].exercises[0].targetReps == 13)
        #expect(applied.mesocycleDays[0].exercises[0].sets == 3)
    }

    @Test func applyEngine_ignoresDisabledCards() {
        let state = CoachActionMutableState()
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease next session volume",
            detail: "Trim one set.",
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(
                    dayKey: "2026-12-24",
                    dayIndex: 4,
                    operation: .adjustVolume,
                    setDelta: -1
                )
            ),
            diff: nil,
            state: .disabled(reason: CoachActionValidator.createProgramReason),
            applyToTemplate: false
        )
        #expect(CoachWeeklyCheckInApplyEngine.apply(card, to: state) == nil)
    }

    @Test func applyEngine_updatesProgramDayEvenWhenALiveSessionContainsTheLift() {
        let exerciseId = UUID()
        let original = CoachActionMutableState(
            activeSession: CoachActionSessionState(
                exercises: [
                    CoachActionPrescription(
                        exerciseId: exerciseId,
                        exerciseName: "Bench Press",
                        sets: 3,
                        reps: "8-12"
                    )
                ]
            ),
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 1,
                    dayKey: "2026-12-21",
                    dayName: "Mon",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(
                            exerciseId: exerciseId,
                            exerciseName: "Bench Press",
                            sets: 4,
                            reps: "6-8"
                        )
                    ]
                ),
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-24",
                    dayName: "Thu",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(
                            exerciseId: exerciseId,
                            exerciseName: "Bench Press",
                            sets: 3,
                            reps: "8-12"
                        )
                    ]
                )
            ]
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Nudge Bench Press target",
            detail: "Add one rep.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: exerciseId,
                    targetReps: 13,
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )

        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(applied.mesocycleDays[0].exercises[0].reps == "6-8")
        #expect(applied.mesocycleDays[1].exercises[0].reps == "13")
        #expect(applied.activeSession?.exercises[0].reps == "13")
    }

    @Test func applyEngine_limitationVolumeDoesNotCutOtherExercises() {
        let benchId = UUID()
        let flyId = UUID()
        let original = CoachActionMutableState(
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-24",
                    dayName: "Thu",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(exerciseId: benchId, exerciseName: "Bench Press", sets: 3, reps: "8-12"),
                        CoachActionPrescription(exerciseId: flyId, exerciseName: "Cable Fly", sets: 3, reps: "12-15")
                    ]
                )
            ]
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease Bench Press volume",
            detail: "Drop one set.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: benchId,
                    targetSets: 2,
                    reason: "Weekly check-in limitation volume"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(applied.mesocycleDays[0].exercises[0].sets == 2)
        #expect(applied.mesocycleDays[0].exercises[1].sets == 3)
    }

    @Test func weeklyWriteBack_changesOnlyThePreviewedDay() throws {
        let fixture = try makeSharedWorkoutFixture()
        let calendar = Calendar.current
        let today = Date()
        let todayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let nextWeek = try #require(calendar.date(byAdding: .day, value: 7, to: today))

        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: fixture.dataVM,
            currentVM: fixture.currentVM,
            now: today,
            calendar: calendar
        )
        let card = progressionCard(exerciseId: fixture.exerciseId, dayKey: todayKey)
        let next = try #require(CoachWeeklyCheckInApplyEngine.apply(card, to: live, targetDayKey: todayKey))
        #expect(
            CoachActionLiveStateAdapter.writeBack(
                next,
                dataVM: fixture.dataVM,
                currentVM: fixture.currentVM,
                now: today,
                calendar: calendar,
                weeklyDayKey: todayKey
            )
        )

        #expect(fixture.dataVM.workout(id: fixture.workoutId)?.exercises.first?.recommendedReps == "8-12")
        guard case .workout(let todayRef) = fixture.dataVM.resolvedScheduleDay(for: today, calendar: calendar) else {
            Issue.record("Expected today's plan to stay a workout")
            return
        }
        #expect(todayRef.libraryWorkoutId != fixture.workoutId)
        #expect(fixture.dataVM.workout(id: todayRef.libraryWorkoutId)?.exercises.first?.recommendedReps == "13")
        guard case .workout(let laterRef) = fixture.dataVM.resolvedScheduleDay(for: nextWeek, calendar: calendar) else {
            Issue.record("Expected next week's matching day to keep the shared workout")
            return
        }
        #expect(laterRef.libraryWorkoutId == fixture.workoutId)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedReps == "13")
        #expect(fixture.currentVM.currentSession?.sessionPlanOrigin == .workout(todayRef.libraryWorkoutId))
    }

    @Test func weeklyWriteBack_keepsLoggedSetsWhenTheLiveSessionDiverged() throws {
        let fixture = try makeSharedWorkoutFixture()
        let other = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        var workout = try #require(fixture.dataVM.workout(id: fixture.workoutId))
        workout.exercises.append(
            WorkoutExercise(id: UUID(), exercise: other, recommendedSets: 3, recommendedReps: "10")
        )
        fixture.dataVM.updateWorkout(workout)
        workout = try #require(fixture.dataVM.workout(id: fixture.workoutId))

        let currentVM = CurrentWorkoutSessionViewModel(dataManager: fixture.dataVM)
        currentVM.startWorkout(workout, sessionPlanOrigin: .workout(fixture.workoutId))
        var session = try #require(currentVM.currentSession)
        session.exerciseLogs[0].workoutExercise.resolution = .concrete(
            ExerciseSnapshot(exerciseId: other.id, nameAtTimeOfLog: other.name)
        )
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 40, reps: 10, restTime: 90, timestamp: Date(), setType: .working)
        ]
        session.exerciseLogs[1].loggedSets = [
            LoggedSet(id: UUID(), weight: 50, reps: 10, restTime: 90, timestamp: Date(), setType: .working)
        ]
        currentVM.replaceCurrentSessionForCoachAction(session)

        let calendar = Calendar.current
        let today = Date()
        let todayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: fixture.dataVM,
            currentVM: currentVM,
            now: today,
            calendar: calendar
        )
        let card = progressionCard(exerciseId: fixture.exerciseId, dayKey: todayKey)
        let next = try #require(CoachWeeklyCheckInApplyEngine.apply(card, to: live, targetDayKey: todayKey))
        #expect(
            CoachActionLiveStateAdapter.writeBack(
                next,
                dataVM: fixture.dataVM,
                currentVM: currentVM,
                now: today,
                calendar: calendar,
                weeklyDayKey: todayKey
            )
        )

        let updated = try #require(currentVM.currentSession)
        #expect(updated.exerciseLogs[0].workoutExercise.exerciseId == other.id)
        #expect(updated.exerciseLogs[0].loggedSets.count == 1)
        #expect(updated.exerciseLogs[1].loggedSets.count == 1)
        #expect(updated.exerciseLogs[1].workoutExercise.recommendedReps == "10")
        #expect(fixture.dataVM.workout(id: fixture.workoutId)?.exercises.first?.recommendedReps == "8-12")
    }

    @Test func weeklyWriteBack_clearsPrefillsWhenAnUnloggedLiftIsSwapped() throws {
        let fixture = try makeSharedWorkoutFixture()
        let replacement = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        var session = try #require(fixture.currentVM.currentSession)
        session.exerciseLogs[0].prefilledSets = [
            LoggedSet(id: UUID(), weight: 185, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ]
        session.exerciseLogs[0].prefilledSetCursor = 0
        fixture.currentVM.replaceCurrentSessionForCoachAction(session)

        let calendar = Calendar.current
        let today = Date()
        let todayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: fixture.dataVM,
            currentVM: fixture.currentVM,
            now: today,
            calendar: calendar
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Swap bench",
            detail: "Limitation-aware swap.",
            payload: .swapExercise(
                SwapExercisePayload(
                    targetScope: .programDay,
                    fromExerciseId: fixture.exerciseId,
                    toExerciseId: replacement.id,
                    preservePrescription: true,
                    programDayKey: todayKey
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
        let next = try #require(CoachWeeklyCheckInApplyEngine.apply(card, to: live, targetDayKey: todayKey))
        #expect(
            CoachActionLiveStateAdapter.writeBack(
                next,
                dataVM: fixture.dataVM,
                currentVM: fixture.currentVM,
                now: today,
                calendar: calendar,
                weeklyDayKey: todayKey
            )
        )

        let updated = try #require(fixture.currentVM.currentSession)
        #expect(updated.exerciseLogs[0].workoutExercise.exerciseId == replacement.id)
        #expect(updated.exerciseLogs[0].loggedSets.isEmpty)
        #expect(updated.exerciseLogs[0].prefilledSets.isEmpty)
        #expect(updated.exerciseLogs[0].prefilledSetCursor == 0)
    }

    @Test func weeklyWriteBack_updatesEachRepeatedLiftOnTheLiveSession() throws {
        let fixture = try makeSharedWorkoutFixture()
        let exercise = try #require(fixture.dataVM.globalExercises.first)
        var workout = try #require(fixture.dataVM.workout(id: fixture.workoutId))
        workout.exercises.append(
            WorkoutExercise(id: UUID(), exercise: exercise, recommendedSets: 3, recommendedReps: "8-12")
        )
        fixture.dataVM.updateWorkout(workout)
        workout = try #require(fixture.dataVM.workout(id: fixture.workoutId))
        fixture.currentVM.startWorkout(workout, sessionPlanOrigin: .workout(fixture.workoutId))
        var session = try #require(fixture.currentVM.currentSession)
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 90, timestamp: Date(), setType: .warmup)
        ]
        for index in session.exerciseLogs.indices {
            session.exerciseLogs[index].prefilledSets = [
                LoggedSet(id: UUID(), weight: 185, reps: 10, restTime: 90, timestamp: Date(), setType: .working),
                LoggedSet(id: UUID(), weight: 205, reps: 6, restTime: 90, timestamp: Date(), setType: .working)
            ]
        }
        session.exerciseLogs[0].advancePrefillCursorAfterLogging()
        session.exerciseLogs[0].advancePrefillCursorAfterLogging()
        fixture.currentVM.replaceCurrentSessionForCoachAction(session)

        let calendar = Calendar.current
        let today = Date()
        let todayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let dayIndex = calendar.component(.weekday, from: today) - 1
        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: fixture.dataVM,
            currentVM: fixture.currentVM,
            now: today,
            calendar: calendar
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease volume",
            detail: "Trim one set.",
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(
                    dayKey: todayKey,
                    dayIndex: dayIndex,
                    operation: .adjustVolume,
                    setDelta: -1
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
        let next = try #require(CoachWeeklyCheckInApplyEngine.apply(card, to: live, targetDayKey: todayKey))
        #expect(
            CoachActionLiveStateAdapter.writeBack(
                next,
                dataVM: fixture.dataVM,
                currentVM: fixture.currentVM,
                now: today,
                calendar: calendar,
                weeklyDayKey: todayKey
            )
        )

        let updated = try #require(fixture.currentVM.currentSession)
        #expect(updated.exerciseLogs.count == 2)
        #expect(updated.exerciseLogs[0].workoutExercise.recommendedSets == 2)
        #expect(updated.exerciseLogs[1].workoutExercise.recommendedSets == 2)
        #expect(updated.exerciseLogs[0].prefilledSets.allSatisfy { $0.weight == 185 && $0.reps == 10 })
        #expect(updated.exerciseLogs[1].prefilledSets.allSatisfy { $0.weight == 185 && $0.reps == 10 })
        #expect(!updated.exerciseLogs[0].prefilledSets.isEmpty)
        #expect(!updated.exerciseLogs[1].prefilledSets.isEmpty)
    }

    @Test func weeklyWriteBack_leavesDynamicTemplateAndOtherSessionAlone() throws {
        let calendar = Calendar.current
        let today = Date()
        let weekEnd = try #require(calendar.dateInterval(of: .weekOfYear, for: today)?.end)
        let laterThisWeek = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: today))
        let targetDate = (laterThisWeek ?? today) < weekEnd ? (laterThisWeek ?? today) : today
        let fixture = try makeDynamicSharedFixture(startSession: targetDate != today)
        let targetKey = TrainingProgramState.dayKey(for: targetDate, calendar: calendar)
        let sessionReps = fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedReps

        let live = CoachActionLiveStateAdapter.mutableState(
            dataVM: fixture.dataVM,
            currentVM: fixture.currentVM,
            now: today,
            calendar: calendar
        )
        let card = progressionCard(exerciseId: fixture.exerciseId, dayKey: targetKey)
        let next = try #require(CoachWeeklyCheckInApplyEngine.apply(card, to: live, targetDayKey: targetKey))
        #expect(
            CoachActionLiveStateAdapter.writeBack(
                next,
                dataVM: fixture.dataVM,
                currentVM: fixture.currentVM,
                now: today,
                calendar: calendar,
                weeklyDayKey: targetKey
            )
        )

        #expect(fixture.dataVM.workout(id: fixture.workoutId)?.exercises.first?.recommendedReps == "8-12")
        #expect(fixture.dataVM.dynamicProgramState?.program.blocks.first?.weeklyTemplates.first?.slots.first?.reps == "8-12")
        if targetDate != today {
            #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedReps == sessionReps)
        }
        guard case .workout(let targetRef) = fixture.dataVM.resolvedScheduleDay(for: targetDate, calendar: calendar) else {
            Issue.record("Expected the previewed day to resolve to the day-specific workout")
            return
        }
        #expect(targetRef.libraryWorkoutId != fixture.workoutId)
        #expect(fixture.dataVM.workout(id: targetRef.libraryWorkoutId)?.exercises.first?.recommendedReps == "13")
    }

    private struct SharedWorkoutFixture {
        let dataVM: DataManager
        let currentVM: CurrentWorkoutSessionViewModel
        let workoutId: UUID
        let exerciseId: UUID
    }

    private func progressionCard(exerciseId: UUID, dayKey: String) -> ValidatedCoachActionCard {
        ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Nudge target",
            detail: "Add one rep.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: exerciseId,
                    targetReps: 13,
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
    }

    private func makeSharedWorkoutFixture() throws -> SharedWorkoutFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)

        let exercise = try #require(dataVM.globalExercises.first)
        let workoutId = dataVM.createWorkout(name: "Push A")
        var workout = try #require(dataVM.workout(id: workoutId))
        workout.exercises = [
            WorkoutExercise(id: UUID(), exercise: exercise, recommendedSets: 3, recommendedReps: "8-12")
        ]
        dataVM.updateWorkout(workout)
        workout = try #require(dataVM.workout(id: workoutId))

        var program = TrainingProgramState.empty(
            anchorDayKey: TrainingProgramState.dayKey(for: Date().addingTimeInterval(-14 * 24 * 60 * 60))
        )
        program.cycleEntries = [.workout(workoutId)]
        program.sessionsPerWeek = 7
        program.preferredWeekdays = [1, 2, 3, 4, 5, 6, 7]
        dataVM.trainingProgram = program
        dataVM.saveTrainingProgram()

        let currentVM = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        currentVM.startWorkout(workout, sessionPlanOrigin: .workout(workoutId))
        return SharedWorkoutFixture(
            dataVM: dataVM,
            currentVM: currentVM,
            workoutId: workoutId,
            exerciseId: exercise.id
        )
    }

    private func makeDynamicSharedFixture(startSession: Bool) throws -> SharedWorkoutFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)

        let exercise = try #require(dataVM.globalExercises.first)
        let workoutId = dataVM.createWorkout(name: "Push A")
        var workout = try #require(dataVM.workout(id: workoutId))
        workout.exercises = [
            WorkoutExercise(id: UUID(), exercise: exercise, recommendedSets: 3, recommendedReps: "8-12")
        ]
        dataVM.updateWorkout(workout)
        workout = try #require(dataVM.workout(id: workoutId))

        let calendar = Calendar.current
        let weekdays = [1, 2, 3, 4, 5, 6, 7]
        let templateId = UUID()
        let template = BlockWeeklyTemplate(
            id: templateId,
            dayName: "Push",
            focus: "Push",
            slots: [
                SplitBuilderEditableSlot(
                    label: "Main",
                    targetMuscleNames: [MuscleGroup.chest.rawValue],
                    sets: 3,
                    reps: "8-12",
                    suggestedExerciseName: exercise.name,
                    suggestedExerciseOverrideId: exercise.id
                )
            ]
        )
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        dataVM.setDynamicProgramState(
            DynamicProgramState(
                program: DynamicProgram(
                    name: "Weekly Check-in",
                    blocks: [
                        ProgramBlock(
                            name: "Block",
                            focus: BlockFocus(kind: .hypertrophy),
                            durationWeeks: 8,
                            weeklyTemplates: [template]
                        )
                    ],
                    defaultSessionsPerWeek: 7,
                    preferredWeekdays: weekdays,
                    busyDayPolicy: .skip
                ),
                anchorDate: weekStart,
                materializedTemplateWorkoutIds: [templateId: workoutId]
            )
        )

        let currentVM = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        if startSession {
            currentVM.startWorkout(workout, sessionPlanOrigin: .workout(workoutId))
        }
        return SharedWorkoutFixture(
            dataVM: dataVM,
            currentVM: currentVM,
            workoutId: workoutId,
            exerciseId: exercise.id
        )
    }
}
