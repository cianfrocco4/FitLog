//
//  ReadinessDailyPlanAdjusterTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

struct ReadinessDailyPlanAdjusterTests {

    // MARK: 1

    @Test func optimalScore_isPushReadyWithoutAddingVolume() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(85, components: fullHealthComponents(hrv: 90, rhr: 88, sleep: 92, load: 80)),
            inputs: healthyInputs(),
            completedSessionCount: 12,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .pushReady)
        #expect(adjustment.setMultiplier == 1.0)
        #expect(adjustment.targetRPEDelta == 0)
        #expect(adjustment.setMultiplier <= 1.0)
        #expect(adjustment.reasons.count <= 3)
        #expect(adjustment.reasons.count == 3)
        #expect(adjustment.headline == ReadinessDailyPlanAdjustment.pushReadyHeadline)
        #expect(adjustment.dataBasis == .fullHealth)
        #expect(adjustment.confidence == .high)
    }

    // MARK: 2

    @Test func goodScore_trainsAsPlanned() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(70, components: fullHealthComponents(hrv: 72, rhr: 70, sleep: 74, load: 70)),
            inputs: healthyInputs(),
            completedSessionCount: 8,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.mode == .asPlanned)
        #expect(adjustment.setMultiplier == 1.0)
        #expect(adjustment.targetRPEDelta == 0)
    }

    // MARK: 3

    @Test func moderateScore_allComponentsAbove40_easesRPEOnly() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(55, components: fullHealthComponents(hrv: 60, rhr: 62, sleep: 58, load: 61)),
            inputs: healthyInputs(),
            completedSessionCount: 6,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .moderateIntensity)
        #expect(adjustment.setMultiplier == 1.0)
        #expect(adjustment.targetRPEDelta == -1)
    }

    // MARK: 4

    @Test func moderateScore_lowSleepComponent_reducesSets() {
        let components = fullHealthComponents(hrv: 80, rhr: 78, sleep: 35, load: 76)
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(50, components: components),
            inputs: healthyInputs(sleepHours: 5.5),
            completedSessionCount: 6,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .moderateIntensity)
        #expect(adjustment.setMultiplier == 0.75)
        #expect(adjustment.targetRPEDelta == -1)
        #expect(adjustment.reasons.first?.component == .sleep)
    }

    // MARK: 5

    @Test func lowScore_halvesVolumeAndDropsRPE() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(40, components: fullHealthComponents(hrv: 42, rhr: 44, sleep: 40, load: 48)),
            inputs: healthyInputs(sleepHours: 7.5, recentHardSets: 10, typicalHardSets72h: 12),
            completedSessionCount: 10,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .lighterVolume)
        #expect(adjustment.setMultiplier == 0.5)
        #expect(adjustment.targetRPEDelta == -2)
        #expect(adjustment.confidence == .high)
    }

    // MARK: 6

    @Test func lowScore_highLoadAndShortSleep_suggestsRecoveryWithoutMutatingPlan() {
        let snap = ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Squat")
        let workout = Workout(
            id: UUID(),
            name: "Legs",
            exercises: [
                WorkoutExercise(id: UUID(), resolution: .concrete(snap), recommendedSets: 4, recommendedReps: "5")
            ]
        )
        let before = workout.exercises.map(\.recommendedSets)
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(35, components: fullHealthComponents(hrv: 50, rhr: 48, sleep: 30, load: 35)),
            inputs: healthyInputs(sleepHours: 5.2, recentHardSets: 22, typicalHardSets72h: 12),
            completedSessionCount: 14,
            plannedWorkout: workout,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .recoveryDay)
        #expect(adjustment.setMultiplier == 0.5)
        #expect(adjustment.targetRPEDelta == -2)
        #expect(workout.exercises.map(\.recommendedSets) == before)
        #expect(adjustment.notes.contains { $0.contains("Legs") && $0.contains("does not change your plan") })
    }

    // MARK: 7

    @Test func trainingLoadOnly_lowLoad_followsBandWithoutHealthValues() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 2,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-12-18")
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: score,
            inputs: inputs,
            completedSessionCount: 4,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.dataBasis == .trainingLoadOnly)
        #expect(adjustment.confidence == .low)
        #expect(adjustment.mode == modeForBand(score.score))
        let text = adjustment.explanationText.lowercased()
        #expect(text.contains("training load only"))
        #expect(text.contains("limited data"))
        #expect(!text.contains("hrv"))
        #expect(!text.contains("sleep"))
        #expect(!text.contains("resting"))
        #expect(!text.contains("bpm"))
        #expect(adjustment.reasons.allSatisfy { $0.component == .trainingLoad })
    }

    // MARK: 8

    @Test func partialHealth_listsOnlyAvailableReasonsAndNamesMissingSignals() {
        let components = [
            component(.sleep, score: 70, weight: 0.30, detail: "You slept 7h — solid recovery duration."),
            component(.trainingLoad, score: 75, weight: 0.15, detail: "Normal training load: 10 hard sets in the 72 hours before today, vs a typical 12."),
            component(.hrv, score: 0, weight: 0.35, detail: "No HRV data from Apple Health yet.", available: false),
            component(.restingHeartRate, score: 0, weight: 0.20, detail: "No resting heart rate data yet.", available: false)
        ]
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(72, components: components),
            inputs: ReadinessInputs(
                hrvSDNNMs: nil,
                hrvBaselineMs: nil,
                restingHeartRateBpm: nil,
                restingHeartRateBaselineBpm: nil,
                sleepHours: 7,
                restorativeSleepFraction: 0.4,
                recentHardSets: 10,
                typicalHardSets72h: 12
            ),
            completedSessionCount: 5,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.dataBasis == .partialHealth([.hrv, .restingHeartRate]))
        #expect(adjustment.reasons.allSatisfy { $0.component == .sleep || $0.component == .trainingLoad })
        #expect(!adjustment.reasons.isEmpty)
        #expect(adjustment.missingHealthSignals == ["HRV", "Resting HR"])
        #expect(adjustment.missingHealthNote == "HRV and resting HR weren't available today.")
        #expect(adjustment.reasons.allSatisfy { !$0.signalText.localizedCaseInsensitiveContains("no hrv") })
    }

    // MARK: 9

    @Test func hrvWithoutBaseline_saysBaselineStillBuildingWithoutPercent() {
        let components = [
            component(
                .hrv,
                score: 65,
                weight: 0.35,
                detail: "HRV 42 ms is 12% below your 28-day baseline."
            )
        ]
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(65, components: components),
            inputs: ReadinessInputs(
                hrvSDNNMs: 42,
                hrvBaselineMs: nil,
                restingHeartRateBpm: nil,
                restingHeartRateBaselineBpm: nil,
                sleepHours: nil,
                restorativeSleepFraction: nil,
                recentHardSets: 8,
                typicalHardSets72h: 12
            ),
            completedSessionCount: 3,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.reasons.count == 1)
        #expect(adjustment.reasons[0].signalText == "HRV baseline still building")
        #expect(!adjustment.reasons[0].signalText.contains("%"))
        #expect(!adjustment.explanationText.contains("%"))
    }

    // MARK: 10

    @Test func placeholderScore_isInsufficientData() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: ReadinessScore.placeholder(dayKey: "2026-12-18"),
            inputs: healthyInputs(),
            completedSessionCount: 5,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.mode == .insufficientData)
        #expect(adjustment.setMultiplier == 1.0)
        #expect(adjustment.targetRPEDelta == 0)
        #expect(adjustment.dataBasis == .none)
        #expect(adjustment.headline == "Train as planned.")
        #expect(adjustment.explanationText.contains("Not enough data yet"))
        #expect(!adjustment.explanationText.contains("55"))
        #expect(!adjustment.explanationText.contains("/100"))
    }

    // MARK: 11

    @Test func nilScoreAndNoSessions_isInsufficientData() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: nil,
            inputs: healthyInputs(),
            completedSessionCount: 0,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.mode == .insufficientData)
        #expect(adjustment.setMultiplier == 1.0)
        #expect(adjustment.dataBasis == .none)
        #expect(!adjustment.explanationText.contains("/100"))
    }

    // MARK: 12

    @Test func nilScoreWithSessions_usesTrainingLoadOnlyPath() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 10,
            typicalHardSets72h: 12
        )
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: nil,
            inputs: inputs,
            completedSessionCount: 4,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        let synthetic = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "training-load")
        #expect(adjustment.dataBasis == .trainingLoadOnly)
        #expect(adjustment.confidence == .low)
        #expect(adjustment.mode == modeForBand(synthetic.score))
        #expect(adjustment.reasons.allSatisfy { $0.component == .trainingLoad })
        let text = adjustment.explanationText.lowercased()
        #expect(text.contains("training load only"))
        #expect(!text.contains("hrv"))
        #expect(!text.contains("sleep"))
        #expect(!text.contains("resting"))
        #expect(!text.contains("bpm"))
    }

    // MARK: 13

    @Test func singleComponentLowScore_capsReductionAndNeverSuggestsRecoveryDay() {
        let components = [
            component(.sleep, score: 25, weight: 0.30, detail: "You slept 4h 30m — shorter than the 7–8h target for lifters.")
        ]
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(30, components: components),
            inputs: healthyInputs(sleepHours: 4.5, recentHardSets: 30, typicalHardSets72h: 12),
            completedSessionCount: 2,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(adjustment.confidence == .low)
        #expect(adjustment.mode == .lighterVolume)
        #expect(adjustment.mode != .recoveryDay)
        #expect(adjustment.setMultiplier == 0.75)
        #expect(adjustment.setMultiplier > 0.5)
        #expect(adjustment.notes.contains(ReadinessDailyPlanAdjustment.limitedDataNote))
    }

    // MARK: 14

    @Test func adjustedSets_roundsUpAndKeepsAtLeastOne() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(40, components: fullHealthComponents(hrv: 40, rhr: 40, sleep: 40, load: 40)),
            inputs: healthyInputs(),
            completedSessionCount: 4,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.setMultiplier == 0.5)
        #expect(adjustment.adjustedSets(for: 3) == 2)
        #expect(adjustment.adjustedSets(for: 1) == 1)
        #expect(ReadinessDailyPlanAdjustment.adjustedSetCount(plannedSets: 3, multiplier: 0.5) == 2)
        #expect(ReadinessDailyPlanAdjustment.adjustedSetCount(plannedSets: 1, multiplier: 0.5) == 1)
    }

    @Test func totalSetsLine_roundsEachExerciseAndSkipsCardio() {
        let bench = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")),
            recommendedSets: 4,
            recommendedReps: "8"
        )
        let row = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Row")),
            recommendedSets: 4,
            recommendedReps: "8"
        )
        let squat = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Squat")),
            recommendedSets: 4,
            recommendedReps: "8"
        )
        #expect(ReadinessDailyPlanAdjustment.totalSetsLine(exercises: [bench, row, squat], multiplier: 0.75) == "12 → 9 sets")

        let threes = [bench, row, squat].map { exercise -> WorkoutExercise in
            var copy = exercise
            copy.recommendedSets = 3
            return copy
        }
        #expect(ReadinessDailyPlanAdjustment.totalSetsLine(exercises: threes, multiplier: 0.75) == nil)

        var cardio = bench
        cardio.recommendedSets = 1
        cardio.cardioPrescription = CardioPrescription(kind: .steadyState, targetDurationSec: 1200)
        let totals = ReadinessDailyPlanAdjustment.summedSets(exercises: [bench, cardio], multiplier: 0.5)
        #expect(totals.planned == 5)
        #expect(totals.adjusted == 3)
    }

    @Test func hrvDetailKeptWhenInputsOmitTheSample() {
        let components = [
            component(
                .hrv,
                score: 40,
                weight: 0.35,
                detail: "HRV 40 ms is 12% below your 28-day baseline."
            )
        ]
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(40, components: components),
            inputs: .empty,
            completedSessionCount: 3,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.reasons[0].signalText == "HRV 40 ms is 12% below your 28-day baseline.")
        #expect(!adjustment.reasons[0].signalText.contains("baseline still building"))
    }

    @Test func overlayAppliesOnlyToTodaysPlannedWorkout() {
        let planned = UUID()
        let other = UUID()
        #expect(ReadinessDailyPlanTargets.appliesToSession(origin: .workout(planned), plannedWorkoutID: planned))
        #expect(!ReadinessDailyPlanTargets.appliesToSession(origin: .workout(other), plannedWorkoutID: planned))
        #expect(!ReadinessDailyPlanTargets.appliesToSession(origin: nil, plannedWorkoutID: planned))
        #expect(!ReadinessDailyPlanTargets.appliesToSession(origin: .workout(planned), plannedWorkoutID: nil))
    }

    // MARK: 15

    @Test func sameInputs_areDeterministic() {
        let score = makeScore(62, components: fullHealthComponents(hrv: 60, rhr: 58, sleep: 64, load: 70))
        let inputs = healthyInputs()
        let first = ReadinessDailyPlanAdjuster.adjust(
            score: score,
            inputs: inputs,
            completedSessionCount: 3,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        let second = ReadinessDailyPlanAdjuster.adjust(
            score: score,
            inputs: inputs,
            completedSessionCount: 3,
            plannedWorkout: nil,
            hasDynamicProgram: true
        )
        #expect(first == second)
    }

    // MARK: 16

    @Test func adjusterRunsForFreeUsersWithoutAccessCheck() {
        let adjustment = ReadinessDailyPlanAdjuster.adjust(
            score: makeScore(85, components: fullHealthComponents(hrv: 90, rhr: 88, sleep: 90, load: 80)),
            inputs: healthyInputs(),
            completedSessionCount: 1,
            plannedWorkout: nil,
            hasDynamicProgram: false
        )
        #expect(adjustment.mode == .pushReady)
        #expect(adjustment.setMultiplier <= 1.0)
    }

    // MARK: 17

    @Test @MainActor func makeLighterWithSkipPolicy_keepsTodayAWorkout() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let dayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let templateId = UUID()
        let workoutId = UUID()
        let slot = SplitBuilderEditableSlot(
            label: "Main",
            targetMuscleNames: [MuscleGroup.chest.rawValue],
            sets: 3,
            reps: "8-12"
        )
        let template = BlockWeeklyTemplate(id: templateId, dayName: "Push", focus: "Push", slots: [slot])
        let block = ProgramBlock(
            name: "Block",
            focus: BlockFocus(kind: .hypertrophy),
            durationWeeks: 8,
            weeklyTemplates: [template]
        )
        let program = DynamicProgram(
            name: "Test",
            blocks: [block],
            defaultSessionsPerWeek: 1,
            preferredWeekdays: [weekday],
            busyDayPolicy: .skip
        )
        let state = DynamicProgramState(
            program: program,
            anchorDate: today,
            materializedTemplateWorkoutIds: [templateId: workoutId]
        )

        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let snap = ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")
        dataVM.userWorkouts = [
            Workout(
                id: workoutId,
                name: "Push",
                exercises: [
                    WorkoutExercise(id: UUID(), resolution: .concrete(snap), recommendedSets: 4, recommendedReps: "8")
                ]
            )
        ]
        dataVM.dynamicProgramState = state

        let before = dataVM.resolvedScheduleDay(for: today, calendar: calendar)
        guard case .workout = before else {
            Issue.record("Fixture did not resolve today to a workout: \(before)")
            return
        }

        let defaults = UserDefaults(suiteName: "fitlog.tests.readinessOverlay.\(UUID().uuidString)")!
        let store = ReadinessDailyPlanOverlayStore(defaults: defaults)
        let proposal = DailyAdjustmentProposal(
            summary: "Make today lighter",
            changes: [DailyAdjustmentChange(kind: .makeLighter, detail: "Reduce sets")],
            rationale: "Low readiness",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
        _ = DailyAdjustApplier.apply(proposal, dataVM: dataVM, dayKey: dayKey, overlayStore: store)

        let after = dataVM.resolvedScheduleDay(for: today, calendar: calendar)
        #expect(after != .rest)
        if case .workout(let ref) = after {
            #expect(ref.libraryWorkoutId == workoutId)
        } else {
            Issue.record("Expected today's plan to stay a workout, got \(after)")
        }
        #expect(dataVM.dynamicProgramState?.busyDayKeys.contains(dayKey) == false)
        #expect(dataVM.dynamicProgramState?.program.busyDayPolicy == .skip)
        #expect(store.overlay(for: dayKey)?.setMultiplier == 0.5)
        #expect(dataVM.userWorkouts.first?.exercises.first?.recommendedSets == 4)
    }

    @Test @MainActor func makeLighterFlexDay_clearsExistingOverlay() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let dayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let templateId = UUID()
        let workoutId = UUID()
        let template = BlockWeeklyTemplate(
            id: templateId,
            dayName: "Push",
            focus: "Push",
            slots: [
                SplitBuilderEditableSlot(
                    label: "Main",
                    targetMuscleNames: [MuscleGroup.chest.rawValue],
                    sets: 4,
                    reps: "8"
                )
            ]
        )
        let program = DynamicProgram(
            name: "Test",
            blocks: [
                ProgramBlock(
                    name: "Block",
                    focus: BlockFocus(kind: .hypertrophy),
                    durationWeeks: 8,
                    weeklyTemplates: [template]
                )
            ],
            defaultSessionsPerWeek: 1,
            preferredWeekdays: [weekday],
            busyDayPolicy: .flexDay
        )
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        dataVM.dynamicProgramState = DynamicProgramState(
            program: program,
            anchorDate: today,
            materializedTemplateWorkoutIds: [templateId: workoutId]
        )
        let defaults = UserDefaults(suiteName: "fitlog.tests.readinessOverlay.flex.\(UUID().uuidString)")!
        let store = ReadinessDailyPlanOverlayStore(defaults: defaults)
        store.acceptHalfVolume(dayKey: dayKey)
        let proposal = DailyAdjustmentProposal(
            summary: "Make today lighter",
            changes: [DailyAdjustmentChange(kind: .makeLighter, detail: "Flex")],
            rationale: "Low readiness",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
        _ = DailyAdjustApplier.apply(proposal, dataVM: dataVM, dayKey: dayKey, overlayStore: store)
        #expect(store.overlay(for: dayKey) == nil)
        #expect(dataVM.dynamicProgramState?.busyDayKeys.contains(dayKey) == true)
        let resolved = dataVM.resolvedScheduleDay(for: today, calendar: calendar)
        #expect(resolved != .rest)
    }

    @Test @MainActor func makeLighterFlexDay_keepsOverlayWhenTodayIsOverridden() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let dayKey = TrainingProgramState.dayKey(for: today, calendar: calendar)
        let templateId = UUID()
        let workoutId = UUID()
        let overrideId = UUID()
        let template = BlockWeeklyTemplate(
            id: templateId,
            dayName: "Push",
            focus: "Push",
            slots: [
                SplitBuilderEditableSlot(
                    label: "Main",
                    targetMuscleNames: [MuscleGroup.chest.rawValue],
                    sets: 4,
                    reps: "8"
                )
            ]
        )
        let program = DynamicProgram(
            name: "Test",
            blocks: [
                ProgramBlock(
                    name: "Block",
                    focus: BlockFocus(kind: .hypertrophy),
                    durationWeeks: 8,
                    weeklyTemplates: [template]
                )
            ],
            defaultSessionsPerWeek: 1,
            preferredWeekdays: [weekday],
            busyDayPolicy: .flexDay
        )
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        dataVM.userWorkouts = [
            Workout(id: overrideId, name: "Override", exercises: [])
        ]
        dataVM.dynamicProgramState = DynamicProgramState(
            program: program,
            anchorDate: today,
            materializedTemplateWorkoutIds: [templateId: workoutId]
        )
        dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: .workout(overrideId))
        let defaults = UserDefaults(suiteName: "fitlog.tests.readinessOverlay.flexOverride.\(UUID().uuidString)")!
        let store = ReadinessDailyPlanOverlayStore(defaults: defaults)
        store.acceptHalfVolume(dayKey: dayKey)
        let proposal = DailyAdjustmentProposal(
            summary: "Make today lighter",
            changes: [DailyAdjustmentChange(kind: .makeLighter, detail: "Flex")],
            rationale: "Low readiness",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
        _ = DailyAdjustApplier.apply(proposal, dataVM: dataVM, dayKey: dayKey, overlayStore: store)
        #expect(store.overlay(for: dayKey)?.setMultiplier == 0.5)
        #expect(dataVM.dynamicProgramState?.busyDayKeys.contains(dayKey) != true)
        if case .workout(let ref) = dataVM.resolvedScheduleDay(for: today, calendar: calendar) {
            #expect(ref.libraryWorkoutId == overrideId)
        } else {
            Issue.record("Expected the day override to stay today's workout")
        }
    }

    // MARK: - Helpers

    private func modeForBand(_ score: Int) -> ReadinessDailyPlanAdjustment.Mode {
        switch score {
        case ..<45:
            return .lighterVolume
        case 45..<65:
            return .moderateIntensity
        case 65..<80:
            return .asPlanned
        default:
            return .pushReady
        }
    }

    private func makeScore(_ value: Int, components: [ReadinessComponent]) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: "2026-12-18",
            computedAt: Date(timeIntervalSince1970: 1_700_000_000),
            score: value,
            band: ReadinessScoreCalculator.band(for: value),
            summary: "Test",
            components: components
        )
    }

    private func component(
        _ kind: ReadinessComponentKind,
        score: Double,
        weight: Double,
        detail: String,
        available: Bool = true
    ) -> ReadinessComponent {
        ReadinessComponent(kind: kind, score: score, weight: weight, detail: detail, isAvailable: available)
    }

    private func fullHealthComponents(hrv: Double, rhr: Double, sleep: Double, load: Double) -> [ReadinessComponent] {
        [
            component(.hrv, score: hrv, weight: 0.35, detail: "HRV is near your 28-day baseline."),
            component(.restingHeartRate, score: rhr, weight: 0.20, detail: "Resting HR is near your baseline."),
            component(.sleep, score: sleep, weight: 0.30, detail: sleep < 40 ? "You slept 5h — shorter than the 7–8h target for lifters." : "You slept 7h 30m — solid recovery duration."),
            component(.trainingLoad, score: load, weight: 0.15, detail: "Normal training load: 10 hard sets in the 72 hours before today, vs a typical 12.")
        ]
    }

    private func healthyInputs(
        sleepHours: Double = 7.5,
        recentHardSets: Int = 10,
        typicalHardSets72h: Double = 12
    ) -> ReadinessInputs {
        ReadinessInputs(
            hrvSDNNMs: 70,
            hrvBaselineMs: 68,
            restingHeartRateBpm: 54,
            restingHeartRateBaselineBpm: 55,
            sleepHours: sleepHours,
            restorativeSleepFraction: 0.4,
            recentHardSets: recentHardSets,
            typicalHardSets72h: typicalHardSets72h
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
