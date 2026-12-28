//
//  RampInTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct RampInTests {
    @Test func defaultStateIsOff() {
        let model = RampInModel(store: InMemoryRampInStore())
        #expect(model.isEnabled == false)
        #expect(model.isActive == false)
        #expect(model.sessionCount == .three)
    }

    @Test func enablingDefaultsToThreeSessionsAndTracksProgress() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn()
        #expect(model.isActive)
        #expect(model.sessionCount == .three)
        #expect(model.remainingSessions == 3)
        #expect(model.progressLine.contains("Session 1 of 3"))
        #expect(model.progressLine.contains("3 sessions left"))

        model.recordCompletedSession(completedSession())
        #expect(model.completedSessions == 1)
        #expect(model.progressLine.contains("Session 2 of 3"))
        #expect(model.progressLine.contains("2 sessions left"))
    }

    @Test func sixSessionCountdownCompletesAutomatically() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn(sessionCount: .six)
        #expect(model.sessionCount == .six)
        for _ in 0..<5 {
            model.recordCompletedSession(completedSession())
        }
        #expect(model.isActive)
        #expect(model.remainingSessions == 1)
        #expect(model.progressLine.contains("Session 6 of 6"))

        model.recordCompletedSession(completedSession())
        #expect(model.isActive == false)
        #expect(model.isEnabled == false)
        #expect(model.remainingSessions == 0)
    }

    @Test func threeSessionCountdownCompletesAutomatically() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn(sessionCount: .three)
        model.recordCompletedSession(completedSession())
        model.recordCompletedSession(completedSession())
        #expect(model.remainingSessions == 1)
        model.recordCompletedSession(completedSession())
        #expect(model.isActive == false)
        #expect(model.envelope.completedAt != nil)
    }

    @Test func sameWorkoutIDDoesNotDoubleCount() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn(sessionCount: .three)
        let session = completedSession()
        model.recordCompletedSession(session)
        model.recordCompletedSession(session)
        #expect(model.completedSessions == 1)
        #expect(model.remainingSessions == 2)
    }

    @Test func emptyAndWarmupOnlySessionsDoNotAdvanceRamp() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn(sessionCount: .three)

        model.recordCompletedSession(emptyCompletedSession())
        #expect(model.completedSessions == 0)
        #expect(model.remainingSessions == 3)

        model.recordCompletedSession(warmupOnlyCompletedSession())
        #expect(model.completedSessions == 0)
        #expect(model.isActive)

        model.recordCompletedSession(completedSession())
        #expect(model.completedSessions == 1)
        #expect(model.remainingSessions == 2)
    }

    @Test func turnOffIsImmediateAndReversible() {
        let model = RampInModel(store: InMemoryRampInStore())
        model.turnOn(sessionCount: .six)
        model.recordCompletedSession(completedSession())
        model.turnOff()
        #expect(model.isActive == false)
        model.turnOn(sessionCount: .three)
        #expect(model.isActive)
        #expect(model.completedSessions == 0)
        #expect(model.sessionCount == .three)
    }

    @Test func inactivityOfferRequiresFourteenDaysAndHonorsDismissal() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let recent = calendar.date(byAdding: .day, value: -13, to: now)!
        let stale = calendar.date(byAdding: .day, value: -14, to: now)!

        #expect(
            RampInInactivityOffer.shouldOffer(
                lastSessionDate: recent,
                now: now,
                isRampActive: false,
                dismissedGapKey: nil,
                calendar: calendar
            ) == false
        )
        #expect(
            RampInInactivityOffer.shouldOffer(
                lastSessionDate: stale,
                now: now,
                isRampActive: false,
                dismissedGapKey: nil,
                calendar: calendar
            )
        )
        #expect(
            RampInInactivityOffer.shouldOffer(
                lastSessionDate: stale,
                now: now,
                isRampActive: true,
                dismissedGapKey: nil,
                calendar: calendar
            ) == false
        )

        let model = RampInModel(store: InMemoryRampInStore())
        #expect(model.shouldShowInactivityOffer(lastSessionDate: stale, now: now, calendar: calendar))
        model.dismissInactivityOffer(lastSessionDate: stale, calendar: calendar)
        #expect(model.shouldShowInactivityOffer(lastSessionDate: stale, now: now, calendar: calendar) == false)

        let laterGap = calendar.date(byAdding: .day, value: -20, to: now)!
        #expect(model.shouldShowInactivityOffer(lastSessionDate: laterGap, now: now, calendar: calendar))
    }

    @Test func recommendOnlyCueMathUsesEightyToEightyFivePercentAndRPECap() {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "Bench",
            targetedMuscles: [.chest, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let early = RampInCueMath.suggestedLoadLb(
            lastTopWeightLb: 200,
            completedSessions: 0,
            plannedSessions: 3,
            exercise: bench
        )
        let later = RampInCueMath.suggestedLoadLb(
            lastTopWeightLb: 200,
            completedSessions: 2,
            plannedSessions: 3,
            exercise: bench
        )
        #expect(early <= 200 * 0.80 + 0.001)
        #expect(later <= 200 * 0.85 + 0.001)
        #expect(early > 0)
        #expect(later >= early)
        #expect(RampInCueMath.cappedRPE(8.5) == 7.0)
        #expect(RampInCueMath.cappedRPE(6.5) == 6.5)
        #expect(RampInCueMath.trimmedWorkingSets(programmedSets: 4, completedSessions: 0, plannedSessions: 3) == 2)
        #expect(RampInCueMath.trimmedWorkingSets(programmedSets: 1, completedSessions: 0, plannedSessions: 3) == 1)
        #expect(RampInCueMath.trimmedWorkingSets(programmedSets: 3, completedSessions: 2, plannedSessions: 3) == 2)

        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseLoad,
            targetWeightLb: 205,
            targetReps: 8,
            targetSets: 4,
            targetRPE: 8.0,
            headline: "Ready to add load.",
            factors: [],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let logged = [
            LoggedSet(id: UUID(), weight: 200, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ]
        let before = logged
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()
        let outcome = RampInOverloadAdjuster.apply(
            recommendation: recommendation,
            envelope: envelope,
            lastTopWeightLb: 200,
            lastReps: 8,
            lastSets: 4,
            displayUnit: .pounds,
            exercise: bench
        )
        #expect(outcome.didAutoApply == false)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.recommendation.targetWeightLb <= 200 * 0.85 + 0.001)
        #expect(outcome.recommendation.targetSets == 2)
        #expect(outcome.notice?.headline.contains("Ramp-in") == true)
        #expect(logged == before)
        #expect(outcome.recommendation.headline.localizedCaseInsensitiveContains("Returning from a break") == false)
    }

    @Test func weekOneOverlayIsReversibleAndNonDestructiveForLocalAndAIPrograms() {
        let original = sampleProgram(generatedWithAI: false)
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()

        let localPreview = RampInProgramOverlay.framedProgram(original, envelope: envelope)
        #expect(original.blocks[0].weeklyTemplates[0].slots[0].sets == 4)
        #expect(localPreview.blocks[0].weeklyTemplates[0].slots[0].sets == 2)
        #expect(localPreview.blocks[0].weeklyTemplates[0].slots[0].sets >= 1)
        #expect(RampInProgramOverlay.originalSetsMatch(original, sampleProgram(generatedWithAI: false)))

        var aiProgram = sampleProgram(generatedWithAI: true)
        let aiOriginalSets = aiProgram.blocks[0].weeklyTemplates[0].slots[0].sets
        let aiPreview = RampInProgramOverlay.framedProgram(aiProgram, envelope: envelope)
        #expect(aiProgram.blocks[0].weeklyTemplates[0].slots[0].sets == aiOriginalSets)
        #expect(aiPreview.blocks[0].weeklyTemplates[0].slots[0].sets == 2)
        #expect(aiPreview.generatedWithAI)

        envelope.isEnabled = false
        let restored = RampInProgramOverlay.framedProgram(original, envelope: envelope)
        #expect(restored.blocks[0].weeklyTemplates[0].slots[0].sets == 4)

        var workout = Workout(
            id: UUID(),
            name: "Push",
            exercises: [
                WorkoutExercise(
                    id: UUID(),
                    exercise: benchPress(),
                    recommendedSets: 4,
                    recommendedReps: "8-12"
                )
            ]
        )
        envelope.isEnabled = true
        envelope.completedSessions = 0
        RampInProgramOverlay.apply(to: &workout, envelope: envelope)
        #expect(workout.exercises[0].recommendedSets == 2)
        #expect(aiProgram.blocks[0].weeklyTemplates[0].slots[0].sets == 4)
    }

    @Test func overlayPreservesAllCardioRowShapes() {
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()

        let prescription = CardioPrescription(kind: .steadyState, targetDurationSec: 600)
        let libraryCardio = Exercise(
            id: UUID(),
            name: "Outdoor Run",
            description: "Run",
            targetedMuscles: [],
            exerciseRole: .accessory,
            modality: .cardio
        )
        let strength = benchPress()

        let direct = WorkoutExercise(
            id: UUID(),
            exercise: strength,
            recommendedSets: 4,
            recommendedReps: "8-12",
            cardioPrescription: prescription
        )
        let flexible = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    label: "Cardio finisher",
                    targetedMuscles: [],
                    recommendedSets: 3,
                    recommendedReps: "1",
                    cardioPrescription: prescription
                )
            ),
            recommendedSets: 3,
            recommendedReps: "1"
        )
        let libraryOnly = WorkoutExercise(
            id: UUID(),
            exercise: libraryCardio,
            recommendedSets: 2,
            recommendedReps: "1"
        )
        let strengthRow = WorkoutExercise(
            id: UUID(),
            exercise: strength,
            recommendedSets: 4,
            recommendedReps: "8-12"
        )

        #expect(direct.cardioPrescription != nil)
        #expect(flexible.cardioPrescription == nil)
        #expect(flexible.effectiveCardioPrescription != nil)
        #expect(libraryOnly.cardioPrescription == nil)
        #expect(libraryOnly.effectiveCardioPrescription == nil)

        var workout = Workout(
            id: UUID(),
            name: "Mixed",
            exercises: [direct, flexible, libraryOnly, strengthRow]
        )
        let library = [strength, libraryCardio]
        RampInProgramOverlay.apply(to: &workout, envelope: envelope, library: library)
        #expect(workout.exercises[0].recommendedSets == 4)
        #expect(workout.exercises[1].recommendedSets == 3)
        #expect(workout.exercises[2].recommendedSets == 2)
        #expect(workout.exercises[3].recommendedSets == 2)

        func prefills(count: Int) -> [LoggedSet] {
            (0..<count).map { _ in
                LoggedSet(
                    id: UUID(),
                    weight: 0,
                    reps: 1,
                    restTime: 60,
                    timestamp: Date(),
                    setType: .working
                )
            }
        }

        var session = WorkoutSession(
            id: UUID(),
            workout: Workout(
                id: UUID(),
                name: "Mixed",
                exercises: [direct, flexible, libraryOnly, strengthRow]
            ),
            startTime: Date(),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: direct, loggedSets: [], prefilledSets: prefills(count: 4)),
                ExerciseLog(id: UUID(), workoutExercise: flexible, loggedSets: [], prefilledSets: prefills(count: 3)),
                ExerciseLog(id: UUID(), workoutExercise: libraryOnly, loggedSets: [], prefilledSets: prefills(count: 2)),
                ExerciseLog(id: UUID(), workoutExercise: strengthRow, loggedSets: [], prefilledSets: prefills(count: 4))
            ]
        )
        let programmed = session.workout
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &session,
            programmedWorkout: programmed,
            envelope: envelope,
            library: library
        )
        #expect(session.workout.exercises[0].recommendedSets == 4)
        #expect(session.workout.exercises[1].recommendedSets == 3)
        #expect(session.workout.exercises[2].recommendedSets == 2)
        #expect(session.workout.exercises[3].recommendedSets == 2)
        #expect(session.exerciseLogs[0].workoutExercise.recommendedSets == 4)
        #expect(session.exerciseLogs[1].workoutExercise.recommendedSets == 3)
        #expect(session.exerciseLogs[2].workoutExercise.recommendedSets == 2)
        #expect(session.exerciseLogs[0].prefilledSets.count == 4)
        #expect(session.exerciseLogs[1].prefilledSets.count == 3)
        #expect(session.exerciseLogs[2].prefilledSets.count == 2)
        #expect(session.exerciseLogs[3].prefilledSets.count == 2)
    }

    @Test func repeatSessionOverlayTrimsVolumeWithoutDoubleReducingLibrarySets() {
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()

        let exercise = benchPress()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 4,
            recommendedReps: "8-12"
        )
        let programmed = Workout(id: UUID(), name: "Push", exercises: [workoutExercise])
        let start = Date()
        let logged = (0..<4).map { offset in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: start.addingTimeInterval(Double(offset) * 90),
                setType: offset == 0 ? .warmup : .working
            )
        }
        var rampedExercise = workoutExercise
        rampedExercise.recommendedSets = 2
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(id: programmed.id, name: "Push", exercises: [rampedExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: rampedExercise, loggedSets: logged)
            ]
        )

        var repeated = WorkoutSession.repeatingFromCompletedSession(completed, now: start.addingTimeInterval(86_400))
        #expect(repeated.workout.exercises[0].recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 3)

        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &repeated,
            programmedWorkout: programmed,
            envelope: envelope
        )
        #expect(repeated.workout.exercises[0].recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].workoutExercise.recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].prefilledSets.filter { $0.setType == .warmup }.count == 1)
        #expect(repeated.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 2)
        #expect(programmed.exercises[0].recommendedSets == 4)
    }

    @Test func repeatSessionOverlayRestoresFlexibleSlotVolumeBeforeTrimming() {
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()

        let bench = benchPress()
        let fly = Exercise(
            id: UUID(),
            name: "Cable Fly",
            description: "Fly",
            targetedMuscles: [.chest],
            exerciseRole: .isolation,
            movementPattern: .horizontalPush
        )
        let slotID = UUID()
        let libraryRow = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    id: slotID,
                    label: "Press",
                    targetedMuscles: [.chest],
                    defaultExerciseId: bench.id,
                    recommendedSets: 4,
                    recommendedReps: "8-12"
                )
            ),
            recommendedSets: 4,
            recommendedReps: "8-12"
        )
        let programmed = Workout(
            id: UUID(),
            name: "Push",
            exercises: [libraryRow],
            templateSlotIdByWorkoutExerciseId: [libraryRow.id: slotID]
        )

        let sessionRowID = UUID()
        let rampedRow = WorkoutExercise(
            id: sessionRowID,
            exercise: fly,
            recommendedSets: 2,
            recommendedReps: "8-12"
        )
        let start = Date()
        let logged = (0..<3).map { offset in
            LoggedSet(
                id: UUID(),
                weight: 25,
                reps: 12,
                restTime: 60,
                timestamp: start.addingTimeInterval(Double(offset) * 60),
                setType: .working
            )
        }
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(
                id: UUID(),
                name: "Push",
                exercises: [rampedRow],
                templateSlotIdByWorkoutExerciseId: [sessionRowID: slotID]
            ),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: rampedRow, loggedSets: logged)
            ],
            sessionPlanOrigin: .workout(programmed.id)
        )

        var repeated = WorkoutSession.repeatingFromCompletedSession(completed, now: start.addingTimeInterval(86_400))
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &repeated,
            programmedWorkout: programmed,
            envelope: envelope
        )
        #expect(repeated.workout.exercises[0].recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].workoutExercise.recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 2)
        #expect(programmed.exercises[0].recommendedSets == 4)
    }

    @Test func repeatSessionOverlayDoesNotTrimTwiceWhenLibraryWorkoutIsMissing() {
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .three
        envelope.startedAt = Date()

        let exercise = benchPress()
        let rampedExercise = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 2,
            recommendedReps: "8-12"
        )
        let start = Date()
        let logged = (0..<3).map { offset in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: start.addingTimeInterval(Double(offset) * 90),
                setType: .working
            )
        }
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [rampedExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: rampedExercise, loggedSets: logged)
            ]
        )

        var repeated = WorkoutSession.repeatingFromCompletedSession(completed, now: start.addingTimeInterval(86_400))
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &repeated,
            programmedWorkout: nil,
            envelope: envelope
        )
        #expect(repeated.workout.exercises[0].recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].workoutExercise.recommendedSets == 2)
        #expect(repeated.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 2)
    }

    @Test func repeatSessionOverlayUsesLaterRampReductionAndRestoresAfterRampEnds() {
        let exercise = benchPress()
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 4,
            recommendedReps: "8-12"
        )
        let programmed = Workout(id: UUID(), name: "Push", exercises: [workoutExercise])
        var rampedExercise = workoutExercise
        rampedExercise.recommendedSets = 2
        let start = Date()
        let logged = (1...3).map { offset in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: start.addingTimeInterval(Double(offset) * 90),
                setType: .working
            )
        }
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(id: programmed.id, name: "Push", exercises: [rampedExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: rampedExercise, loggedSets: logged)
            ]
        )

        var laterEnvelope = RampInEnvelopeV1.empty
        laterEnvelope.isEnabled = true
        laterEnvelope.sessionCount = .six
        laterEnvelope.completedSessions = 3
        laterEnvelope.startedAt = start
        var laterRepeat = WorkoutSession.repeatingFromCompletedSession(completed, now: start.addingTimeInterval(86_400))
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &laterRepeat,
            programmedWorkout: programmed,
            envelope: laterEnvelope
        )
        #expect(laterRepeat.workout.exercises[0].recommendedSets == 3)
        #expect(laterRepeat.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 3)

        var endedRepeat = WorkoutSession.repeatingFromCompletedSession(completed, now: start.addingTimeInterval(86_400))
        RampInProgramOverlay.applyRepeatSessionOverlay(
            to: &endedRepeat,
            programmedWorkout: programmed,
            envelope: .empty
        )
        #expect(endedRepeat.workout.exercises[0].recommendedSets == 4)
        #expect(endedRepeat.exerciseLogs[0].workoutExercise.recommendedSets == 4)
        #expect(endedRepeat.exerciseLogs[0].prefilledSets.filter { $0.setType == .working }.count == 3)
    }

    @Test func repeatingAfterReplaceUsesRampProgressFromTheSessionJustCompleted() throws {
        let previousEnvelope = UserDefaults.standard.data(forKey: UserDefaultsRampInStore.storageKey)
        defer {
            if let previousEnvelope {
                UserDefaults.standard.set(previousEnvelope, forKey: UserDefaultsRampInStore.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: UserDefaultsRampInStore.storageKey)
            }
        }

        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .six
        envelope.completedSessions = 2
        envelope.startedAt = Date()
        try UserDefaultsRampInStore().saveEnvelope(envelope)

        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let exercise = benchPress()
        let programmedRow = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 4,
            recommendedReps: "8-12"
        )
        let programmed = Workout(id: UUID(), name: "Push", exercises: [programmedRow])
        dataVM.userWorkouts = [programmed]

        var rampedRow = programmedRow
        rampedRow.recommendedSets = 2
        let start = Date()
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(id: programmed.id, name: "Push", exercises: [rampedRow]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: rampedRow,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 8,
                            restTime: 90,
                            timestamp: start,
                            setType: .working
                        )
                    ]
                )
            ],
            sessionPlanOrigin: .workout(programmed.id)
        )
        dataVM.appendCompletedSession(completed)

        let activeRow = WorkoutExercise(
            id: UUID(),
            exercise: exercise,
            recommendedSets: 3,
            recommendedReps: "12"
        )
        vm.startWorkout(Workout(id: UUID(), name: "Arms", exercises: [activeRow]))
        #expect(vm.logSet(exerciseIndex: 0, weight: 30, reps: 12, restTime: 60))

        var pending: PendingWorkoutReplace?
        vm.startWorkoutRepeatingFromCompleted(completed, now: start.addingTimeInterval(86_400)) {
            pending = $0
        }
        let confirmation = try #require(pending)
        #expect(confirmation.repeatsAsPrefill)
        #expect(confirmation.resumedSession?.workout.exercises[0].recommendedSets == 2)

        vm.stopThenApplyResumedSession(
            try #require(confirmation.resumedSession),
            repeatsAsPrefill: true
        )
        #expect(RampInRuntime.currentEnvelope().completedSessions == 3)
        #expect(vm.currentSession?.workout.exercises[0].recommendedSets == 3)
        #expect(vm.currentSession?.exerciseLogs[0].workoutExercise.recommendedSets == 3)
    }

    @Test func promptBlockIsBoundedAndEmptyWhenOff() {
        #expect(RampInPromptBlock.build(envelope: .empty) == "")
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .six
        envelope.startedAt = Date()
        let block = RampInPromptBlock.build(envelope: envelope)
        #expect(block.contains(RampInPromptBlock.openingDelimiter))
        #expect(block.contains(RampInPromptBlock.closingDelimiter))
        #expect(block.contains("RPE 6–7") || block.contains("RPE 6-7"))
        #expect(block.contains("Keep saved working-set volume intact"))
        #expect(block.contains("1–2 fewer working sets") == false)
        #expect(block.count <= RampInPromptBlock.maxCharacters)
        #expect(RampInPromptBlock.guardrailInstruction.contains("not medical advice"))
        #expect(RampInPromptBlock.guardrailInstruction.contains("saved working-set volume intact"))
        #expect(RampInCopy.subtitle.contains("3–6 sessions") || RampInCopy.subtitle.contains("3-6 sessions"))
        #expect(RampInCopy.featureTitle == "Ramp-in")
        #expect(RampInCopy.subtitle.localizedCaseInsensitiveContains("Returning from a break") == false)
    }

    @Test func storeRoundTripAndCorruptPayloadReturnsOff() throws {
        let suite = "fitlog.tests.rampIn.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsRampInStore(defaults: defaults)
        var envelope = RampInEnvelopeV1.empty
        envelope.isEnabled = true
        envelope.sessionCount = .six
        envelope.startedAt = Date()
        try store.saveEnvelope(envelope)
        #expect(store.loadEnvelope().isActive)
        #expect(store.loadEnvelope().sessionCount == .six)

        defaults.set(Data("not-json".utf8), forKey: UserDefaultsRampInStore.storageKey)
        #expect(store.loadEnvelope() == .empty)
    }

    private func completedSession() -> WorkoutSession {
        let start = Date()
        let exercise = benchPress()
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise, recommendedReps: "8-12")
        let set = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: start,
            setType: .working
        )
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set])
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(1_800),
            exerciseLogs: [log]
        )
    }

    private func emptyCompletedSession() -> WorkoutSession {
        let start = Date()
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Quick workout", exercises: []),
            startTime: start,
            endTime: start.addingTimeInterval(30),
            exerciseLogs: []
        )
    }

    private func warmupOnlyCompletedSession() -> WorkoutSession {
        let start = Date()
        let exercise = benchPress()
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise, recommendedReps: "8-12")
        let set = LoggedSet(
            id: UUID(),
            weight: 45,
            reps: 8,
            restTime: 60,
            timestamp: start,
            setType: .warmup
        )
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set])
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(300),
            exerciseLogs: [log]
        )
    }

    private func benchPress() -> Exercise {
        Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "Bench",
            targetedMuscles: [.chest, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
    }

    private func sampleProgram(generatedWithAI: Bool) -> DynamicProgram {
        let slot = SplitBuilderEditableSlot(
            label: "Horizontal push",
            targetMuscleNames: ["Chest"],
            sets: 4,
            reps: "8-12",
            suggestedExerciseName: "Barbell Bench Press"
        )
        let template = BlockWeeklyTemplate(dayName: "Push", focus: "Push", slots: [slot])
        let block = ProgramBlock(
            name: "Base",
            focus: BlockFocus(kind: .hypertrophy),
            durationWeeks: 4,
            weeklyTemplates: [template]
        )
        return DynamicProgram(
            name: "Sample",
            blocks: [block],
            defaultSessionsPerWeek: 3,
            generatedWithAI: generatedWithAI
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
