//
//  MuscleRecoveryGuardrailEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MuscleRecoveryGuardrailEngineTests {
    private let now = MuscleRecoveryGuardrailEngineTests.fixedNow
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private static var fixedNow: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        components.hour = 18
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_766_167_200)
    }

    @Test func coldStartReturnsClearWithNoFalseAlarms() {
        let bench = benchPress()
        let push = workout(name: "Push Day", exercises: [bench])
        let report = evaluate(workout: push, sessions: [], library: [bench.id: bench])

        #expect(report.severity == .clear)
        #expect(report.isBlocking == false)
        #expect(report.isAdvisoryOnly == true)
        #expect(report.suggestedAlternative == nil)
        #expect(report.affectedMuscles.allSatisfy { $0.state == .recovered })
        #expect(report.affectedMuscles.contains { $0.group == .chest && $0.role == .primary })
    }

    @Test func emptyHistoryNeverBlocks() {
        let squat = backSquat()
        let legs = workout(name: "Legs", exercises: [squat])
        let report = evaluate(workout: legs, sessions: [], library: [squat.id: squat])
        #expect(report.isBlocking == false)
        #expect(report.severity == .clear)
    }

    @Test func heavilyFatiguedPrimaryMusclesTriggerHighFatigueAndSuggestFresherTemplate() {
        let bench = benchPress()
        let squat = backSquat()
        let push = workout(name: "Push Day", exercises: [bench])
        let legs = workout(name: "Legs Day", exercises: [squat])
        let session = heavySession(exercise: bench, hoursAgo: 18, sets: 8)

        let report = evaluate(
            workout: push,
            sessions: [session],
            library: [bench.id: bench, squat.id: squat],
            candidates: [push, legs]
        )

        #expect(report.severity == .highFatigue)
        #expect(report.isBlocking == false)
        #expect(report.isAdvisoryOnly == true)
        let chest = report.affectedMuscles.first { $0.group == .chest }
        #expect(chest?.role == .primary)
        #expect(chest?.state == .fatigued)
        #expect((chest?.remainingHours ?? 0) > 0)
        #expect((chest?.recoveryPercent ?? 100) < 55)
        #expect(report.why.contains("Chest"))
        #expect(report.options.contains { $0.localizedCaseInsensitiveContains("Proceed anyway") })
        #expect(report.options.contains { $0.localizedCaseInsensitiveContains("drop 1 set") })
        #expect(report.suggestedAlternative?.workoutId == legs.id)
        #expect(report.suggestedAlternative?.workoutName == "Legs Day")
    }

    @Test func conditioningTemplatesAreNotSuggestedAsStrengthAlternatives() {
        let bench = benchPress()
        let squat = backSquat()
        let run = Exercise(
            id: UUID(),
            name: "Easy Run",
            description: "",
            targetedMuscles: [],
            modality: .cardio
        )
        let push = workout(name: "Push Day", exercises: [bench])
        let legs = workout(name: "Legs Day", exercises: [squat])
        let cardio = Workout(
            id: UUID(),
            name: "Conditioning",
            exercises: [WorkoutExercise(id: UUID(), exercise: run)],
            workoutKind: .cardio
        )
        let session = heavySession(exercise: bench, hoursAgo: 18, sets: 8)
        let report = evaluate(
            workout: push,
            sessions: [session],
            library: [bench.id: bench, squat.id: squat, run.id: run],
            candidates: [push, cardio, legs]
        )
        #expect(report.suggestedAlternative?.workoutId == legs.id)
        #expect(report.suggestedAlternative?.workoutName != "Conditioning")
    }

    @Test func futureTargetDateUsesTheSameClockTimeAsNow() {
        let squat = backSquat()
        let legs = workout(name: "Legs", exercises: [squat])
        let session = heavySession(exercise: squat, hoursAgo: 30, sets: 6)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let report = MuscleRecoveryGuardrailEngine.evaluate(
            workout: legs,
            targetDate: tomorrow,
            sessions: [session],
            exercisesById: [squat.id: squat],
            now: now,
            calendar: calendar
        )
        let instant = MuscleRecoveryGuardrailEngine.evaluationInstant(
            targetDate: tomorrow,
            now: now,
            calendar: calendar
        )
        #expect(calendar.component(.hour, from: instant) == calendar.component(.hour, from: now))
        #expect(report.affectedMuscles.first { $0.group == .quads }?.state == .recovered)
    }

    @Test func futureEvaluationKeepsClockTimeAcrossDaylightSaving() {
        var dstCalendar = Calendar(identifier: .gregorian)
        dstCalendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        let now = dstCalendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 18)) ?? Date()
        let target = dstCalendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 0)) ?? now
        let instant = MuscleRecoveryGuardrailEngine.evaluationInstant(
            targetDate: target,
            now: now,
            calendar: dstCalendar
        )
        #expect(dstCalendar.component(.hour, from: instant) == 18)
        #expect(dstCalendar.component(.day, from: instant) == 8)
    }

    @Test func cardioAndConditioningTemplatesReturnClear() {
        let run = Exercise(
            id: UUID(),
            name: "Easy Run",
            description: "",
            targetedMuscles: [],
            modality: .cardio
        )
        let cardio = Workout(
            id: UUID(),
            name: "Conditioning",
            exercises: [WorkoutExercise(id: UUID(), exercise: run)],
            workoutKind: .cardio
        )
        let bench = benchPress()
        let session = heavySession(exercise: bench, hoursAgo: 12, sets: 8)
        let report = evaluate(
            workout: cardio,
            sessions: [session],
            library: [run.id: run, bench.id: bench]
        )
        #expect(report.severity == .clear)
        #expect(report.isBlocking == false)
        #expect(report.affectedMuscles.isEmpty)
        #expect(report.suggestedAlternative == nil)
    }

    @Test func recoveringPrimaryMusclesTriggerCaution() {
        let squat = backSquat()
        let legs = workout(name: "Legs", exercises: [squat])
        // 6 hard sets → 48h required. 47h is still recovering, and Thursday is not yesterday.
        let session = heavySession(exercise: squat, hoursAgo: 47, sets: 6)
        let report = evaluate(workout: legs, sessions: [session], library: [squat.id: squat])
        #expect(report.severity == .caution)
        #expect(report.isBlocking == false)
        #expect(report.affectedMuscles.first { $0.group == .quads }?.state == .recovering)
    }

    @Test func secondaryOnlyFatigueIsCautionNotHighFatigue() {
        let bench = benchPress()
        let raise = Exercise(
            id: UUID(),
            name: "Lateral Raise",
            description: "",
            targetedMuscles: [.sideDelts],
            exerciseRole: .isolation
        )
        let push = workout(name: "Push Day", exercises: [bench])
        let session = heavySession(exercise: raise, hoursAgo: 10, sets: 6)
        let report = evaluate(
            workout: push,
            sessions: [session],
            library: [bench.id: bench, raise.id: raise]
        )
        #expect(report.affectedMuscles.first { $0.group == .chest }?.state == .recovered)
        #expect(report.affectedMuscles.first { $0.group == .shoulders }?.role == .secondary)
        #expect(report.affectedMuscles.first { $0.group == .shoulders }?.state == .fatigued)
        #expect(report.severity == .caution)
        #expect(report.isBlocking == false)
    }

    @Test func recoveryThresholdBoundariesAreDeterministic() {
        let squat = backSquat()
        let legs = workout(name: "Legs", exercises: [squat])
        let library = [squat.id: squat]
        let required = MuscleVolumeRecoveryEngine.requiredRecoveryHours(
            group: .quads,
            sessionSets: 6,
            meanRPE: nil,
            readiness: nil
        )
        #expect(abs(required - 48.0) < 0.001)
        let recoveringBoundary = required * 0.55

        let justFatigued = evaluate(
            workout: legs,
            sessions: [heavySession(exercise: squat, hoursAgo: recoveringBoundary - 0.25, sets: 6)],
            library: library
        )
        #expect(justFatigued.affectedMuscles.first { $0.group == .quads }?.state == .fatigued)
        #expect(justFatigued.severity == .highFatigue)

        let justRecovering = evaluate(
            workout: legs,
            sessions: [heavySession(exercise: squat, hoursAgo: recoveringBoundary + 0.25, sets: 6)],
            library: library
        )
        #expect(justRecovering.affectedMuscles.first { $0.group == .quads }?.state == .recovering)

        // 47h is still recovering, and Thursday is not yesterday, so severity stays caution.
        let atRecovering = evaluate(
            workout: legs,
            sessions: [heavySession(exercise: squat, hoursAgo: 47, sets: 6)],
            library: library
        )
        #expect(atRecovering.affectedMuscles.first { $0.group == .quads }?.state == .recovering)
        #expect(atRecovering.severity == .caution)

        let justBeforeRecovered = evaluate(
            workout: legs,
            sessions: [heavySession(exercise: squat, hoursAgo: required - 0.25, sets: 6)],
            library: library
        )
        #expect(justBeforeRecovered.affectedMuscles.first { $0.group == .quads }?.state == .recovering)

        let atRecovered = evaluate(
            workout: legs,
            sessions: [heavySession(exercise: squat, hoursAgo: required + 0.25, sets: 6)],
            library: library
        )
        #expect(atRecovered.affectedMuscles.first { $0.group == .quads }?.state == .recovered)
        #expect(atRecovered.severity == .clear)
        #expect(atRecovered.affectedMuscles.first { $0.group == .quads }?.recoveryPercent == 100)
    }

    @Test func multiDayRecoveryWindowStillFlagsUntilRequiredHoursElapse() {
        let bench = benchPress()
        let push = workout(name: "Push Day", exercises: [bench])
        // Chest base 48h, 8 sets → volume multiplier 1.0. After 47h still recovering.
        let session = heavySession(exercise: bench, hoursAgo: 47, sets: 8)
        let report = evaluate(workout: push, sessions: [session], library: [bench.id: bench])
        #expect(report.severity == .caution)
        #expect((report.affectedMuscles.first { $0.group == .chest }?.remainingHours ?? 0) > 0)
    }

    @Test func reportsAreDeterministicAndNeverPersistBlocking() {
        let bench = benchPress()
        let push = workout(name: "Push Day", exercises: [bench])
        let session = heavySession(exercise: bench, hoursAgo: 18, sets: 8)
        let first = evaluate(workout: push, sessions: [session], library: [bench.id: bench])
        let second = evaluate(workout: push, sessions: [session], library: [bench.id: bench])
        #expect(first == second)
        #expect(first.isBlocking == false)
        #expect(MuscleRecoveryGuardrailSeverity.allCases.contains(.recoveryConflict))
    }

    @Test func backToBackRecoveringPrimaryIsRecoveryConflict() {
        let squat = backSquat()
        let legs = workout(name: "Legs", exercises: [squat])
        let session = heavySession(exercise: squat, hoursAgo: 36, sets: 6)
        let report = evaluate(workout: legs, sessions: [session], library: [squat.id: squat])
        // 36h is recovering, and yesterday's session shares quads → conflict rather than plain caution.
        #expect(report.severity == .recoveryConflict)
        #expect(report.isBlocking == false)
    }

    // MARK: - Helpers

    private func evaluate(
        workout: Workout,
        sessions: [WorkoutSession],
        library: [UUID: Exercise],
        candidates: [Workout] = []
    ) -> MuscleRecoveryGuardrailReport {
        MuscleRecoveryGuardrailEngine.evaluate(
            workout: workout,
            targetDate: now,
            sessions: sessions,
            exercisesById: library,
            candidateWorkouts: candidates,
            readiness: nil,
            now: now,
            calendar: calendar
        )
    }

    private func workout(name: String, exercises: [Exercise]) -> Workout {
        Workout(
            id: UUID(),
            name: name,
            exercises: exercises.map { WorkoutExercise(id: UUID(), exercise: $0, recommendedSets: 3) }
        )
    }

    private func benchPress() -> Exercise {
        Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
    }

    private func backSquat() -> Exercise {
        Exercise(
            id: UUID(),
            name: "Barbell Back Squat",
            description: "",
            targetedMuscles: [.quads, .glutes],
            exerciseRole: .compound,
            movementPattern: .squat
        )
    }

    private func heavySession(exercise: Exercise, hoursAgo: Double, sets: Int) -> WorkoutSession {
        let end = now.addingTimeInterval(-hoursAgo * 3600)
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let logged = (0..<sets).map { _ in
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 8,
                restTime: 90,
                timestamp: end,
                setType: .working
            )
        }
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: logged)
        let workout = Workout(id: UUID(), name: "Logged", exercises: [workoutExercise])
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: end.addingTimeInterval(-2_700),
            endTime: end,
            exerciseLogs: [log]
        )
    }
}
