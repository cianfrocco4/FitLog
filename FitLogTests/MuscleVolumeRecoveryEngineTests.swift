//
//  MuscleVolumeRecoveryEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MuscleVolumeRecoveryEngineTests {
    private let now = MuscleVolumeRecoveryEngineTests.fixedNow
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

    @Test func everyMuscleGroupCaseIsCoveredByCanonicalSwitch() {
        for muscle in MuscleGroup.allCases {
            _ = CanonicalMuscleGroup.canonical(for: muscle)
        }
        #expect(CanonicalMuscleGroup.canonical(for: .neck) == nil)
        #expect(CanonicalMuscleGroup.canonical(for: .other) == nil)
        #expect(CanonicalMuscleGroup.canonical(for: .upperChest) == .chest)
        #expect(CanonicalMuscleGroup.canonical(for: .posteriorChain) == .hamstrings)
        #expect(CanonicalMuscleGroup.allCases.count == 10)
    }

    @Test func benchPressExcludesWarmupsAndCreditsPrimaryAndSecondary() {
        let bench = benchPress()
        let session = session(
            exercise: bench,
            start: now.addingTimeInterval(-3_600),
            sets: [
                loggedSet(weight: 95, reps: 8, type: .warmup),
                loggedSet(weight: 135, reps: 8, type: .working),
                loggedSet(weight: 135, reps: 8, type: .working),
                loggedSet(weight: 135, reps: 8, type: .working),
            ]
        )
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [bench.id: bench],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: report).effectiveSets == 3.0)
        #expect(card(.shoulders, in: report).effectiveSets == 1.5)
        #expect(card(.triceps, in: report).effectiveSets == 1.5)
        #expect(report.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
    }

    @Test func inclineBenchDoesNotDoubleCountChest() {
        let incline = Exercise(
            id: UUID(),
            name: "Incline Bench Press",
            description: "",
            targetedMuscles: [.upperChest, .chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let credits = MuscleVolumeRecoveryEngine.muscleCredits(for: incline)
        #expect(credits.map(\.0) == [.chest, .shoulders, .triceps])
        #expect(credits.map(\.1) == [1.0, 0.5, 0.5])

        let session = session(
            exercise: incline,
            start: now.addingTimeInterval(-3_600),
            sets: [loggedSet(weight: 115, reps: 8, type: .working)]
        )
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [incline.id: incline],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: report).effectiveSets == 1.0)
    }

    @Test func chestVolumeZoneBoundaries() {
        let landmarks = CanonicalMuscleGroup.chest.landmarks
        #expect(MuscleVolumeRecoveryEngine.zone(for: 7.9, landmarks: landmarks) == .belowMEV)
        #expect(MuscleVolumeRecoveryEngine.zone(for: 8.0, landmarks: landmarks) == .productive)
        #expect(MuscleVolumeRecoveryEngine.zone(for: 18.0, landmarks: landmarks) == .productive)
        #expect(MuscleVolumeRecoveryEngine.zone(for: 18.5, landmarks: landmarks) == .high)
        #expect(MuscleVolumeRecoveryEngine.zone(for: 22.0, landmarks: landmarks) == .high)
        #expect(MuscleVolumeRecoveryEngine.zone(for: 22.1, landmarks: landmarks) == .aboveMRV)
    }

    @Test func quadsRecoveryStatesAt18h36hAnd72h() {
        let squat = backSquat()
        // 6 hard sets → volume multiplier 1.0; no RPE; nil readiness → 1.0.
        // Quads base 48h → required 48h. 0.55 * 48 = 26.4h.
        // 18h → fatigued; 36h → recovering; 72h → recovered.
        func report(hoursAgo: Double) -> MuscleVolumeRecoveryReport {
            let end = now.addingTimeInterval(-hoursAgo * 3600)
            let session = session(
                exercise: squat,
                start: end.addingTimeInterval(-2_700),
                end: end,
                sets: (0..<6).map { _ in loggedSet(weight: 185, reps: 5, type: .working) }
            )
            return MuscleVolumeRecoveryEngine.report(
                sessions: [session],
                exercisesById: [squat.id: squat],
                window: .rollingSevenDays,
                readiness: nil,
                now: now,
                calendar: calendar
            )
        }

        let at18 = card(.quads, in: report(hoursAgo: 18)).recovery
        #expect(at18.state == .fatigued)
        #expect(at18.summary == "Recently trained — 18h ago")

        let at36 = card(.quads, in: report(hoursAgo: 36)).recovery
        #expect(at36.state == .recovering)
        #expect(at36.summary.hasPrefix("Recovering — ~"))

        let at72 = card(.quads, in: report(hoursAgo: 72)).recovery
        #expect(at72.state == .recovered)
        #expect(at72.summary == "Recovered — ready to train")
    }

    @Test func lowReadinessLengthensRecoveryWhileNilReadinessDoesNot() {
        let squat = backSquat()
        let end = now.addingTimeInterval(-50 * 3600)
        let session = session(
            exercise: squat,
            start: end.addingTimeInterval(-2_700),
            end: end,
            sets: (0..<6).map { _ in loggedSet(weight: 185, reps: 5, type: .working) }
        )
        let library = [squat.id: squat]

        let unmeasured = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: library,
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        let placeholder = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: library,
            window: .rollingSevenDays,
            readiness: ReadinessScore.placeholder(dayKey: "2026-12-19"),
            now: now,
            calendar: calendar
        )
        let low = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: library,
            window: .rollingSevenDays,
            readiness: measured(band: .low, score: 35),
            now: now,
            calendar: calendar
        )

        let baselineHours = card(.quads, in: unmeasured).recovery.requiredHours
        #expect(abs(baselineHours - 48.0) < 0.001)
        #expect(abs(card(.quads, in: placeholder).recovery.requiredHours - 48.0) < 0.001)
        #expect(abs(card(.quads, in: low).recovery.requiredHours - 57.6) < 0.001)
        #expect(card(.quads, in: unmeasured).recovery.state == .recovered)
        #expect(card(.quads, in: low).recovery.state != .recovered)
        #expect(unmeasured.disclaimer == ReadinessDailyPlanAdjustment.medicalFooter)
    }

    @Test func dropSetWeightingAddsQuarterPerSegmentAndCapsAtOnePointFive() {
        #expect(MuscleVolumeRecoveryEngine.effectiveHardSets(for: loggedSet(weight: 50, reps: 10, type: .working)) == 1.0)

        let oneDrop = loggedSet(
            weight: 50,
            reps: 10,
            type: .dropSet,
            drops: [DropSetSegment(weight: 40, reps: 8)]
        )
        #expect(MuscleVolumeRecoveryEngine.effectiveHardSets(for: oneDrop) == 1.25)

        let twoDrops = loggedSet(
            weight: 50,
            reps: 10,
            type: .dropSet,
            drops: [
                DropSetSegment(weight: 40, reps: 8),
                DropSetSegment(weight: 30, reps: 8),
            ]
        )
        #expect(MuscleVolumeRecoveryEngine.effectiveHardSets(for: twoDrops) == 1.5)

        let threeDrops = loggedSet(
            weight: 50,
            reps: 10,
            type: .dropSet,
            drops: [
                DropSetSegment(weight: 40, reps: 8),
                DropSetSegment(weight: 30, reps: 8),
                DropSetSegment(weight: 20, reps: 8),
            ]
        )
        #expect(MuscleVolumeRecoveryEngine.effectiveHardSets(for: threeDrops) == 1.5)

        let curl = Exercise(
            id: UUID(),
            name: "Dumbbell Curl",
            description: "",
            targetedMuscles: [.biceps],
            exerciseRole: .isolation
        )
        let session = session(
            exercise: curl,
            start: now.addingTimeInterval(-3_600),
            sets: [twoDrops]
        )
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [curl.id: curl],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.biceps, in: report).effectiveSets == 1.5)
    }

    @Test func calendarWeekAndRollingSevenDayWindowsDiverge() {
        // Saturday 19 Dec 2026. Calendar week is Mon 14 Dec – Sun 20 Dec.
        // Rolling 7 days starts Sat 12 Dec 18:00.
        let bench = benchPress()
        let lastSunday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 10))
            ?? now.addingTimeInterval(-6.3 * 86_400)
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10))
            ?? now.addingTimeInterval(-5.3 * 86_400)

        let sundaySession = session(
            exercise: bench,
            start: lastSunday,
            sets: [loggedSet(weight: 135, reps: 8, type: .working)]
        )
        let mondaySession = session(
            exercise: bench,
            start: monday,
            sets: [
                loggedSet(weight: 135, reps: 8, type: .working),
                loggedSet(weight: 135, reps: 8, type: .working),
            ]
        )
        let library = [bench.id: bench]
        let sessions = [sundaySession, mondaySession]

        let rolling = MuscleVolumeRecoveryEngine.report(
            sessions: sessions,
            exercisesById: library,
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        let weekly = MuscleVolumeRecoveryEngine.report(
            sessions: sessions,
            exercisesById: library,
            window: .calendarWeek,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: rolling).effectiveSets == 3.0)
        #expect(card(.chest, in: weekly).effectiveSets == 2.0)
        #expect(weekly.windowStart == calendar.startOfDay(for: monday))
    }

    @Test func reportsAreDeterministic() {
        let bench = benchPress()
        let session = session(
            exercise: bench,
            start: now.addingTimeInterval(-7_200),
            sets: [loggedSet(weight: 135, reps: 8, type: .working, rpe: 8)]
        )
        let first = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [bench.id: bench],
            window: .rollingSevenDays,
            readiness: measured(band: .good, score: 70),
            now: now,
            calendar: calendar
        )
        let second = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [bench.id: bench],
            window: .rollingSevenDays,
            readiness: measured(band: .good, score: 70),
            now: now,
            calendar: calendar
        )
        #expect(first == second)
    }

    @Test func missingLibraryIdFallsBackToExerciseNameAndSeed() {
        let loggedId = UUID()
        let renamed = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let logged = Exercise(
            id: loggedId,
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [],
            isCustom: true
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: logged)
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: workoutExercise,
            loggedSets: [
                loggedSet(weight: 135, reps: 8, type: .working),
                loggedSet(weight: 135, reps: 8, type: .working),
            ]
        )
        let start = now.addingTimeInterval(-3_600)
        let missingIdSession = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(2_700),
            exerciseLogs: [log]
        )

        let libraryFallback = MuscleVolumeRecoveryEngine.report(
            sessions: [missingIdSession],
            exercisesById: [renamed.id: renamed],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: libraryFallback).effectiveSets == 2.0)

        let seedFallback = MuscleVolumeRecoveryEngine.report(
            sessions: [missingIdSession],
            exercisesById: [:],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: seedFallback).effectiveSets == 2.0)
        #expect(StrengthExerciseSeed.allExercises().contains { $0.name == "Barbell Bench Press" })
        #expect(StrengthExerciseMetadataCatalog.byName["Barbell Bench Press"] != nil)

        let emptyCustom = Exercise(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.other],
            isCustom: true
        )
        let usableDuplicate = Exercise(
            id: UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF") ?? UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .triceps],
            exerciseRole: .compound
        )
        let shadowed = MuscleVolumeRecoveryEngine.report(
            sessions: [missingIdSession],
            exercisesById: [emptyCustom.id: emptyCustom, usableDuplicate.id: usableDuplicate],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: shadowed).effectiveSets == 2.0)

        let seedBeatsEmpty = MuscleVolumeRecoveryEngine.report(
            sessions: [missingIdSession],
            exercisesById: [emptyCustom.id: emptyCustom],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.chest, in: seedBeatsEmpty).effectiveSets == 2.0)
    }

    @Test func equalEndTimesPickDeterministicRecoverySession() {
        let squat = backSquat()
        let end = now.addingTimeInterval(-18 * 3600)
        let lowId = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()
        let highId = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF") ?? UUID()

        func makeSession(id: UUID, setCount: Int, rpe: Double) -> WorkoutSession {
            let workoutExercise = WorkoutExercise(id: UUID(), exercise: squat)
            let sets = (0..<setCount).map { _ in loggedSet(weight: 185, reps: 5, type: .working, rpe: rpe) }
            let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: sets)
            return WorkoutSession(
                id: id,
                workout: Workout(id: UUID(), name: "Legs", exercises: [workoutExercise]),
                startTime: end.addingTimeInterval(-2_700),
                endTime: end,
                exerciseLogs: [log]
            )
        }

        // Same end time: higher uuidString wins the descending tie-break.
        // High-id session has 10 hard sets (volume multiplier 1.25); low-id has 3 (0.85).
        let sessions = [
            makeSession(id: lowId, setCount: 3, rpe: 7.0),
            makeSession(id: highId, setCount: 10, rpe: 9.0),
        ]
        let first = MuscleVolumeRecoveryEngine.report(
            sessions: sessions,
            exercisesById: [squat.id: squat],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        let reversed = MuscleVolumeRecoveryEngine.report(
            sessions: sessions.reversed(),
            exercisesById: [squat.id: squat],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(first == reversed)
        let expectedHours = MuscleVolumeRecoveryEngine.requiredRecoveryHours(
            group: .quads,
            sessionSets: 10,
            meanRPE: 9.0,
            readiness: nil
        )
        #expect(abs(card(.quads, in: first).recovery.requiredHours - expectedHours) < 0.001)
        #expect(card(.quads, in: first).recovery.state == .fatigued)
    }

    @Test func timedSetsDoNotCountTowardVolume() {
        let plank = Exercise(
            id: UUID(),
            name: "Plank",
            description: "",
            targetedMuscles: [.core],
            exerciseRole: .isolation
        )
        let session = session(
            exercise: plank,
            start: now.addingTimeInterval(-1_800),
            sets: [loggedSet(weight: 0, reps: 45, type: .timed)]
        )
        let report = MuscleVolumeRecoveryEngine.report(
            sessions: [session],
            exercisesById: [plank.id: plank],
            window: .rollingSevenDays,
            readiness: nil,
            now: now,
            calendar: calendar
        )
        #expect(card(.core, in: report).effectiveSets == 0)
    }

    // MARK: - Fixtures

    private func card(_ group: CanonicalMuscleGroup, in report: MuscleVolumeRecoveryReport) -> MuscleVolumeCard {
        report.cards.first { $0.group == group } ?? MuscleVolumeCard(
            group: group,
            effectiveSets: -1,
            zone: .belowMEV,
            landmarks: group.landmarks,
            recovery: MuscleRecoveryStatus(
                state: .recovered,
                summary: "",
                hoursSinceLastTrained: nil,
                requiredHours: 0,
                remainingHours: 0
            )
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

    private func loggedSet(
        weight: Double,
        reps: Int,
        type: ExerciseSetType,
        rpe: Double? = nil,
        drops: [DropSetSegment] = []
    ) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: now,
            setType: type,
            dropSegments: drops,
            rpe: rpe
        )
    }

    private func session(
        exercise: Exercise,
        start: Date,
        end: Date? = nil,
        sets: [LoggedSet]
    ) -> WorkoutSession {
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: sets)
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Test", exercises: [workoutExercise]),
            startTime: start,
            endTime: end ?? start.addingTimeInterval(2_700),
            exerciseLogs: [log]
        )
    }

    private func measured(band: ReadinessBand, score: Int) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: "2026-12-19",
            computedAt: now,
            score: score,
            band: band,
            summary: band.displayTitle,
            components: [
                ReadinessComponent(
                    kind: .hrv,
                    score: Double(score),
                    weight: 1,
                    detail: "Measured HRV available.",
                    isAvailable: true
                )
            ]
        )
    }
}
