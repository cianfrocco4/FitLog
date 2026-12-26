//
//  CoachWeeklyCheckInEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachWeeklyCheckInEngineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    /// Thursday 24 Dec 2026, 15:00 UTC. ISO week 2026-W52.
    private var now: Date { date(2026, 12, 24, 15) }

    @Test func emptyUser_isSuppressed() {
        let input = baseInput(
            completedSessionsLastWeek: 0,
            plannedSessionsLastWeek: 0,
            completedSessionsPriorWeek: 0,
            lifetimeCompletedSessions: 0,
            hasScheduledPlan: false,
            hasRecentTrainingActivity: false
        )
        #expect(CoachWeeklyCheckInEngine.shouldOffer(input) == false)
        #expect(CoachWeeklyCheckInEngine.checkIn(for: input) == nil)
    }

    @Test func scheduledPlanWithoutHistory_stillOffersCheckIn() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 0,
                plannedSessionsLastWeek: 3,
                completedSessionsPriorWeek: 0,
                lifetimeCompletedSessions: 0,
                hasScheduledPlan: true,
                hasRecentTrainingActivity: false
            )
        )
        #expect(checkIn != nil)
        #expect(checkIn?.summary.adherenceLine.contains("0 of 3") == true)
    }

    @Test func summary_includesAdherencePRsVolumeReadinessAndLimitations() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 3,
                plannedSessionsLastWeek: 4,
                prCountLastWeek: 2,
                prHighlight: "Bench Press 185 lb",
                volumeLastWeekLbRep: 12_400,
                volumePriorWeekLbRep: 10_000,
                readinessLastWeek: [
                    CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-15", score: 70),
                    CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-16", score: 66)
                ],
                readinessPriorWeekAverage: 64,
                limitationSummary: "Limitations: Shoulder (avoid)"
            )
        )
        let summary = try! #require(checkIn?.summary)
        #expect(summary.adherenceLine.contains("3 of 4"))
        #expect(summary.prLine.contains("2 strength wins"))
        #expect(summary.prLine.contains("Bench Press 185 lb"))
        #expect(summary.volumeLine.contains("up from the week before"))
        #expect(summary.readinessLine?.contains("68") == true)
        #expect(summary.limitationLine?.contains("Shoulder") == true)
        #expect(summary.pauseAware == false)
    }

    @Test func consistencyLock_usesPauseAwareAdherenceAndSkipsOverload() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 1,
                plannedSessionsLastWeek: 4,
                consistencyLockActive: true,
                consistencyLockReasonTitle: "Travel",
                progressionCandidate: progressingBench,
                nextTrainingDayIndex: 4,
                nextTrainingDayKey: "2026-12-24",
                nextTrainingDayName: "Thu",
                nextTrainingFocus: "Push A",
                hasActiveProgram: true
            )
        )
        let summary = try! #require(checkIn?.summary)
        #expect(summary.pauseAware)
        #expect(summary.adherenceLine.localizedCaseInsensitiveContains("paused"))
        #expect(!summary.adherenceLine.localizedCaseInsensitiveContains("missed"))
        #expect(summary.consistencyLockLine?.contains("Travel") == true)
        #expect(checkIn?.proposals.contains(where: { $0.kind == .progressionNudge }) == false)
        #expect(checkIn?.proposals.contains(where: { $0.kind == .adherenceDeload }) == false)
    }

    @Test func progressionNudge_whenLiftMovedAndAdherenceHeld() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 4,
                plannedSessionsLastWeek: 4,
                progressionCandidate: progressingBench,
                hasActiveProgram: true
            )
        )
        let proposal = try! #require(checkIn?.proposals.first)
        #expect(proposal.kind == .progressionNudge)
        #expect(proposal.card.diff?.beforeSummary.contains("Bench Press") == true)
        #expect(proposal.card.diff?.afterSummary.contains("13") == true)
        #expect(proposal.card.state == .ready)
        if case .applySessionAdjustment(let payload) = proposal.card.payload {
            #expect(payload.targetReps == 13)
        } else {
            Issue.record("Expected a session adjustment payload")
        }
    }

    @Test func lowReadiness_proposesVolumeModerationInsteadOfOverload() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 4,
                plannedSessionsLastWeek: 4,
                readinessLastWeek: [
                    CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-15", score: 38),
                    CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-17", score: 42)
                ],
                progressionCandidate: progressingBench,
                nextTrainingDayIndex: 4,
                nextTrainingDayKey: "2026-12-24",
                nextTrainingDayName: "Thu",
                nextTrainingFocus: "Push A",
                hasActiveProgram: true
            )
        )
        #expect(checkIn?.proposals.map(\.kind) == [.readinessDeload])
        #expect(checkIn?.proposals.first?.card.diff?.afterSummary.contains("-1 sets") == true)
    }

    @Test func incompletePlanHistory_doesNotTreatFewerSessionsAsDroppedAdherence() {
        let incomplete = baseInput(
            completedSessionsLastWeek: 2,
            plannedSessionsLastWeek: 0,
            completedSessionsPriorWeek: 4,
            plannedSessionsLastWeekIsComplete: false,
            progressionCandidate: progressingBench,
            hasActiveProgram: true
        )
        let checkIn = CoachWeeklyCheckInEngine.checkIn(for: incomplete)
        #expect(CoachWeeklyCheckInEngine.isAdherenceDropped(incomplete) == false)
        #expect(checkIn?.proposals.contains(where: { $0.kind == .adherenceDeload }) == false)
    }

    @Test func droppedAdherence_proposesLighterRebuild() {
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 1,
                plannedSessionsLastWeek: 4,
                nextTrainingDayIndex: 4,
                nextTrainingDayKey: "2026-12-24",
                nextTrainingDayName: "Thu",
                nextTrainingFocus: "Push A",
                hasActiveProgram: true
            )
        )
        #expect(checkIn?.proposals.first?.kind == .adherenceDeload)
    }

    @Test func proposalIDs_stayStableAcrossRefreshForTheSameWeek() {
        let input = baseInput(
            completedSessionsLastWeek: 4,
            plannedSessionsLastWeek: 4,
            progressionCandidate: progressingBench,
            hasActiveProgram: true
        )
        let first = CoachWeeklyCheckInEngine.checkIn(for: input)
        let second = CoachWeeklyCheckInEngine.checkIn(for: input)
        #expect(first?.proposals.map(\.id) == second?.proposals.map(\.id))
        #expect(
            first?.proposals.first?.id
                == CoachWeeklyCheckInEngine.stableProposalID(weekKey: "2026-W52", kind: .progressionNudge)
        )
    }

    @Test func limitationAvoid_proposesSwapAndCapsAtThree() {
        let fromId = UUID()
        let toId = UUID()
        let overlap = CoachWeeklyCheckInLimitationOverlap(
            scheduled: CoachWeeklyCheckInScheduledExercise(
                exerciseId: fromId,
                exerciseName: "Bench Press",
                sets: 3,
                reps: "8-12",
                dayIndex: 4,
                dayKey: "2026-12-24",
                dayName: "Thu"
            ),
            mode: .avoid,
            regionTitle: "Shoulder",
            swapToExerciseId: toId,
            swapToExerciseName: "Floor Press"
        )
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 1,
                plannedSessionsLastWeek: 4,
                readinessLastWeek: [
                    CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-16", score: 40)
                ],
                limitationSummary: "Limitations: Shoulder (avoid)",
                limitationOverlap: overlap,
                progressionCandidate: progressingBench,
                nextTrainingDayIndex: 4,
                nextTrainingDayKey: "2026-12-24",
                nextTrainingDayName: "Thu",
                nextTrainingFocus: "Push A",
                hasActiveProgram: true
            )
        )
        let kinds = checkIn?.proposals.map(\.kind) ?? []
        #expect(kinds.count <= CoachWeeklyCheckInEngine.maxProposals)
        #expect(kinds.first == .limitationSwap)
        #expect(kinds.contains(.progressionNudge) == false)
        if case .swapExercise(let payload) = checkIn?.proposals.first?.card.payload {
            #expect(payload.fromExerciseId == fromId)
            #expect(payload.toExerciseId == toId)
            #expect(payload.targetScope == .programDay)
        } else {
            Issue.record("Expected a program-day swap")
        }
    }

    @Test func limitationModify_cutsSetsOnTheOverlappingExerciseOnly() {
        let exerciseId = UUID()
        let overlap = CoachWeeklyCheckInLimitationOverlap(
            scheduled: CoachWeeklyCheckInScheduledExercise(
                exerciseId: exerciseId,
                exerciseName: "Bench Press",
                sets: 3,
                reps: "8-12",
                dayIndex: 4,
                dayKey: "2026-12-24",
                dayName: "Thu"
            ),
            mode: .modifyCapLoad,
            regionTitle: "Shoulder",
            swapToExerciseId: nil,
            swapToExerciseName: nil
        )
        let checkIn = CoachWeeklyCheckInEngine.checkIn(
            for: baseInput(
                completedSessionsLastWeek: 4,
                plannedSessionsLastWeek: 4,
                limitationOverlap: overlap,
                hasActiveProgram: true
            )
        )
        let proposal = try! #require(checkIn?.proposals.first)
        #expect(proposal.kind == .limitationVolume)
        #expect(proposal.targetDayKey == "2026-12-24")
        if case .applySessionAdjustment(let payload) = proposal.card.payload {
            #expect(payload.exerciseId == exerciseId)
            #expect(payload.targetSets == 2)
        } else {
            Issue.record("Expected an exercise-scoped volume adjustment")
        }
    }

    @Test func snapshotBuilder_countsLastWeekAdherenceVolumeAndPRs() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "8-12")
        let prior = session(
            exercise: workoutExercise,
            sets: [workingSet(weight: 175, reps: 8), workingSet(weight: 175, reps: 8), workingSet(weight: 175, reps: 8)],
            endedAt: date(2026, 12, 10, 18)
        )
        let lastWeek = session(
            exercise: workoutExercise,
            sets: [workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12)],
            endedAt: date(2026, 12, 16, 18)
        )
        let workout = Workout(id: UUID(), name: "Push A", exercises: [workoutExercise])
        var program = TrainingProgramState.empty(anchorDayKey: "2026-12-01")
        program.cycleEntries = [.workout(workout.id)]
        program.sessionsPerWeek = 3
        program.preferredWeekdays = [2, 4, 6]

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [prior, lastWeek],
            trainingProgram: program,
            workouts: [workout],
            exercises: [bench],
            readinessLastWeek: [CoachWeeklyCheckInReadinessPoint(dayKey: "2026-12-16", score: 72)],
            readinessPriorWeekAverage: 70,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            now: now,
            calendar: calendar
        )

        #expect(input.weekKey == "2026-W51")
        #expect(input.reviewedWeekKey == "2026-W51")
        #expect(input.completedSessionsLastWeek == 1)
        #expect(input.plannedSessionsLastWeek == 3)
        #expect(input.prCountLastWeek == 1)
        #expect(input.prHighlight?.contains("Bench Press") == true)
        #expect(input.prHighlight?.contains("lb") == true)
        #expect(input.nextTrainingDayKey == "2026-12-25" || input.nextTrainingDayKey == "2026-12-24")
        #expect(input.volumeLastWeekLbRep == 185 * 12 * 3)
        #expect(input.progressionCandidate?.exerciseName == "Bench Press")
        #expect(input.hasScheduledPlan)
        #expect(CoachWeeklyCheckInEngine.checkIn(for: input) != nil)
    }

    @Test func snapshotBuilder_emptyUserHasNoActivityOrPlan() {
        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [],
            trainingProgram: .empty(anchorDayKey: "2026-12-24"),
            workouts: [],
            exercises: [],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            now: now,
            calendar: calendar
        )
        #expect(input.lifetimeCompletedSessions == 0)
        #expect(input.hasScheduledPlan == false)
        #expect(CoachWeeklyCheckInEngine.checkIn(for: input) == nil)
    }

    @Test func snapshotBuilder_flagsLimitationOverlapOnNextSession() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let floor = Exercise(
            id: UUID(),
            name: "Floor Press",
            description: "",
            targetedMuscles: [.chest, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let row = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "8-12")
        let workout = Workout(id: UUID(), name: "Push A", exercises: [row])
        var program = TrainingProgramState.empty(anchorDayKey: "2026-12-21")
        program.cycleEntries = [.workout(workout.id)]
        program.sessionsPerWeek = 3
        program.preferredWeekdays = [2, 4, 6]
        let limitation = TrainingLimitation(
            region: .shoulder,
            movementPatterns: [.horizontalPush],
            mode: .avoid
        )

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [
                session(
                    exercise: row,
                    sets: [workingSet(weight: 135, reps: 8)],
                    endedAt: date(2026, 12, 16, 18)
                )
            ],
            trainingProgram: program,
            workouts: [workout],
            exercises: [bench, floor],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [limitation],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            now: now,
            calendar: calendar
        )

        #expect(input.limitationOverlap?.scheduled.exerciseName == "Bench Press")
        #expect(input.limitationOverlap?.mode == .avoid)
        #expect(input.limitationSummary?.contains("Shoulder") == true)
    }

    @Test func snapshotBuilder_usesResolvedPlanDaysAndKilogramPRCopy() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "8-12")
        let prior = session(
            exercise: workoutExercise,
            sets: [workingSet(weight: 175, reps: 8)],
            endedAt: date(2026, 12, 10, 18)
        )
        let lastWeek = session(
            exercise: workoutExercise,
            sets: [workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12)],
            endedAt: date(2026, 12, 16, 18)
        )
        let workout = Workout(id: UUID(), name: "Push A", exercises: [workoutExercise])
        let planDays = [
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 14, 0), dayKey: "2026-12-14", libraryWorkoutId: workout.id),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 15, 0), dayKey: "2026-12-15", libraryWorkoutId: nil),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 16, 0), dayKey: "2026-12-16", libraryWorkoutId: workout.id),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 17, 0), dayKey: "2026-12-17", libraryWorkoutId: nil),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 18, 0), dayKey: "2026-12-18", libraryWorkoutId: workout.id),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 19, 0), dayKey: "2026-12-19", libraryWorkoutId: nil),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 20, 0), dayKey: "2026-12-20", libraryWorkoutId: nil),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 25, 0), dayKey: "2026-12-25", libraryWorkoutId: workout.id),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 28, 0), dayKey: "2026-12-28", libraryWorkoutId: workout.id)
        ]

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [prior, lastWeek],
            trainingProgram: .empty(anchorDayKey: "2026-12-24"),
            workouts: [workout],
            exercises: [bench],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .kilograms,
            hasDynamicProgram: true,
            hasActiveSession: false,
            planDays: planDays,
            now: now,
            calendar: calendar
        )

        #expect(input.plannedSessionsLastWeek == 3)
        #expect(input.nextTrainingDayKey == "2026-12-25")
        #expect(input.prHighlight?.contains("kg") == true)
        #expect(input.prHighlight?.contains("lb") == false)
        #expect(input.progressionCandidate?.dayKey == "2026-12-25")
    }

    @Test func snapshotBuilder_doesNotPreviewAWorkoutInTheFollowingWeek() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let row = WorkoutExercise(id: UUID(), exercise: bench)
        let workout = Workout(id: UUID(), name: "Push A", exercises: [row])
        let planDays = [
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 28, 0), dayKey: "2026-12-28", libraryWorkoutId: workout.id)
        ]
        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [
                session(exercise: row, sets: [workingSet(weight: 135, reps: 8)], endedAt: date(2026, 12, 16, 18))
            ],
            trainingProgram: .empty(anchorDayKey: "2026-12-24"),
            workouts: [workout],
            exercises: [bench],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: true,
            hasActiveSession: false,
            planDays: planDays,
            now: now,
            calendar: calendar
        )
        #expect(input.nextTrainingDayKey == nil)
    }

    @Test func snapshotBuilder_progressionTargetsLaterDayThatContainsTheLift() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let squat = Exercise(
            id: UUID(),
            name: "Back Squat",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .squat
        )
        let benchRow = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "8-12")
        let squatRow = WorkoutExercise(id: UUID(), exercise: squat, recommendedSets: 3, recommendedReps: "5-8")
        let push = Workout(id: UUID(), name: "Push A", exercises: [benchRow])
        let legs = Workout(id: UUID(), name: "Legs A", exercises: [squatRow])
        let lastWeek = session(
            exercise: benchRow,
            sets: [workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12), workingSet(weight: 185, reps: 12)],
            endedAt: date(2026, 12, 16, 18)
        )
        let planDays = [
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 24, 0), dayKey: "2026-12-24", libraryWorkoutId: legs.id),
            CoachWeeklyCheckInPlanDay(date: date(2026, 12, 25, 0), dayKey: "2026-12-25", libraryWorkoutId: push.id)
        ]
        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [lastWeek],
            trainingProgram: .empty(anchorDayKey: "2026-12-24"),
            workouts: [push, legs],
            exercises: [bench, squat],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: true,
            hasActiveSession: false,
            planDays: planDays,
            now: now,
            calendar: calendar
        )
        #expect(input.nextTrainingDayKey == "2026-12-24")
        #expect(input.progressionCandidate?.exerciseName == "Bench Press")
        #expect(input.progressionCandidate?.dayKey == "2026-12-25")
    }

    @Test func snapshotBuilder_doesNotInventPlannedSessionsWhenLastWeekIsUnrecorded() {
        var program = TrainingProgramState.empty(anchorDayKey: "2026-12-22")
        program.sessionsPerWeek = 4
        program.cycleEntries = [.workout(UUID())]
        let planDays = (14...20).map { day in
            CoachWeeklyCheckInPlanDay(
                date: date(2026, 12, day, 0),
                dayKey: String(format: "2026-12-%02d", day),
                libraryWorkoutId: nil,
                hasRecordedAssignment: false
            )
        }
        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [],
            trainingProgram: program,
            workouts: [],
            exercises: [],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            planDays: planDays,
            now: now,
            calendar: calendar
        )
        #expect(input.plannedSessionsLastWeek == 0)
        #expect(input.plannedSessionsLastWeekIsComplete == false)
        #expect(CoachWeeklyCheckInEngine.makeSummary(input).adherenceLine.contains("planned") == false)
    }

    @Test func snapshotBuilder_partialFreezeDoesNotTreatRecordedDaysAsTheFullPlan() {
        let workoutId = UUID()
        let planDays = (14...20).map { day in
            CoachWeeklyCheckInPlanDay(
                date: date(2026, 12, day, 0),
                dayKey: String(format: "2026-12-%02d", day),
                libraryWorkoutId: day == 16 ? workoutId : nil,
                hasRecordedAssignment: day == 16
            )
        }
        var program = TrainingProgramState.empty(anchorDayKey: "2026-12-01")
        program.cycleEntries = [.workout(workoutId)]
        program.sessionsPerWeek = 3
        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [],
            trainingProgram: program,
            workouts: [],
            exercises: [],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            planDays: planDays,
            now: now,
            calendar: calendar
        )
        #expect(input.plannedSessionsLastWeekIsComplete == false)
        #expect(input.plannedSessionsLastWeek == 0)
    }

    // MARK: - Helpers

    private var progressingBench: CoachWeeklyCheckInProgressionCandidate {
        CoachWeeklyCheckInProgressionCandidate(
            exerciseId: UUID(),
            exerciseName: "Bench Press",
            currentWeightLb: 185,
            currentSets: 3,
            currentReps: "8-12",
            proposedReps: 13,
            dayKey: "2026-12-24",
            dayIndex: 4
        )
    }

    private func baseInput(
        completedSessionsLastWeek: Int = 3,
        plannedSessionsLastWeek: Int = 3,
        completedSessionsPriorWeek: Int = 3,
        plannedSessionsLastWeekIsComplete: Bool = true,
        lifetimeCompletedSessions: Int = 8,
        prCountLastWeek: Int = 0,
        prHighlight: String? = nil,
        volumeLastWeekLbRep: Double = 8_000,
        volumePriorWeekLbRep: Double = 8_000,
        readinessLastWeek: [CoachWeeklyCheckInReadinessPoint] = [],
        readinessPriorWeekAverage: Double? = nil,
        limitationSummary: String? = nil,
        limitationOverlap: CoachWeeklyCheckInLimitationOverlap? = nil,
        consistencyLockActive: Bool = false,
        consistencyLockReasonTitle: String? = nil,
        hasScheduledPlan: Bool = true,
        hasRecentTrainingActivity: Bool = true,
        progressionCandidate: CoachWeeklyCheckInProgressionCandidate? = nil,
        nextTrainingDayIndex: Int? = nil,
        nextTrainingDayKey: String? = nil,
        nextTrainingDayName: String? = nil,
        nextTrainingFocus: String? = nil,
        hasActiveProgram: Bool = true,
        hasActiveSession: Bool = false
    ) -> CoachWeeklyCheckInInput {
        CoachWeeklyCheckInInput(
            now: now,
            calendar: calendar,
            weekKey: "2026-W52",
            reviewedWeekKey: "2026-W51",
            completedSessionsLastWeek: completedSessionsLastWeek,
            plannedSessionsLastWeek: plannedSessionsLastWeek,
            plannedSessionsLastWeekIsComplete: plannedSessionsLastWeekIsComplete,
            completedSessionsPriorWeek: completedSessionsPriorWeek,
            lifetimeCompletedSessions: lifetimeCompletedSessions,
            prCountLastWeek: prCountLastWeek,
            prHighlight: prHighlight,
            volumeLastWeekLbRep: volumeLastWeekLbRep,
            volumePriorWeekLbRep: volumePriorWeekLbRep,
            readinessLastWeek: readinessLastWeek,
            readinessPriorWeekAverage: readinessPriorWeekAverage,
            limitationSummary: limitationSummary,
            limitationOverlap: limitationOverlap,
            consistencyLockActive: consistencyLockActive,
            consistencyLockReasonTitle: consistencyLockReasonTitle,
            hasScheduledPlan: hasScheduledPlan,
            hasRecentTrainingActivity: hasRecentTrainingActivity,
            progressionCandidate: progressionCandidate,
            nextTrainingDayIndex: nextTrainingDayIndex,
            nextTrainingDayKey: nextTrainingDayKey,
            nextTrainingDayName: nextTrainingDayName,
            nextTrainingFocus: nextTrainingFocus,
            weightUnit: .pounds,
            hasActiveProgram: hasActiveProgram,
            hasActiveSession: hasActiveSession
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }

    private func workingSet(weight: Double, reps: Int) -> LoggedSet {
        LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: now, setType: .working)
    }

    private func session(exercise: WorkoutExercise, sets: [LoggedSet], endedAt: Date) -> WorkoutSession {
        let workout = Workout(id: UUID(), name: "Push A", exercises: [exercise])
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: sets)]
        )
    }
}
