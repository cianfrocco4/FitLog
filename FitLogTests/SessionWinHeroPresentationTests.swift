//
//  SessionWinHeroPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct SessionWinHeroPresentationTests {

    @Test func volumeDelta_positiveNegativeFlatAndUnits() {
        let previous = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 100, reps: 10)]
        )
        let heavier = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 142, reps: 10)]
        )
        let lighter = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 80, reps: 10)]
        )
        let same = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 100, reps: 10)]
        )

        let up = SessionWinHeroBuilder.volumeDelta(
            currentVolumePounds: SessionWinHeroBuilder.sessionVolumePounds(heavier),
            currentSession: heavier,
            previous: previous
        )
        #expect(up.direction == .up)
        #expect(up.deltaPounds == 420)
        let upHero = hero(session: heavier, previous: [previous], volume: 1_420)
        #expect(upHero.deltaCaption(unit: .pounds) == "+420 lb vs last Push A")
        let kgDelta = WeightStoreConversion.displayValue(storedPounds: 420, unit: .kilograms)
        #expect(upHero.deltaCaption(unit: .kilograms) == "+\(String(format: "%.0f", kgDelta)) kg vs last Push A")
        #expect(!upHero.deltaCaption(unit: .kilograms).contains("lb"))

        let down = SessionWinHeroBuilder.volumeDelta(
            currentVolumePounds: SessionWinHeroBuilder.sessionVolumePounds(lighter),
            currentSession: lighter,
            previous: previous
        )
        #expect(down.direction == .down)
        #expect(down.deltaPounds == -200)
        let downHero = hero(session: lighter, previous: [previous], volume: 800)
        #expect(downHero.deltaCaption(unit: .pounds) == "−200 lb vs last Push A")

        let flat = SessionWinHeroBuilder.volumeDelta(
            currentVolumePounds: SessionWinHeroBuilder.sessionVolumePounds(same),
            currentSession: same,
            previous: previous
        )
        #expect(flat.direction == .flat)
        let flatHero = hero(session: same, previous: [previous], volume: 1_000)
        #expect(flatHero.deltaCaption(unit: .pounds) == "Same volume as last Push A")
        #expect(flatHero.deltaCaption(unit: .kilograms) == "Same volume as last Push A")
    }

    @Test func volumeDelta_hidesRoundedZeroDisplayChanges() {
        let previous = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 100, reps: 10)]
        )
        let tinyGain = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 100.06, reps: 10)]
        )
        let presentation = hero(session: tinyGain, previous: [previous], volume: 1_000.6)
        #expect(presentation.volume.direction == .up)
        #expect(presentation.deltaCaption(unit: .pounds) == "+1 lb vs last Push A")
        #expect(presentation.deltaCaption(unit: .kilograms) == "Same volume as last Push A")
        #expect(presentation.displayedDeltaDirection(unit: .kilograms) == .flat)
        #expect(!presentation.deltaCaption(unit: .kilograms).contains("+0"))
        #expect(!presentation.deltaCaption(unit: .pounds).contains("+0"))
    }

    @Test func cardioOnly_comparesDurationInsteadOfVolume() {
        let previous = cardioSession(name: "Morning Run", endedAt: 1_700_000_000, durationSeconds: 1_800)
        let current = cardioSession(name: "Morning Run", endedAt: 1_700_100_000, durationSeconds: 1_920)
        let built = WorkoutCompletionSummary(
            id: current.id,
            workoutName: "Morning Run",
            durationSeconds: 1_920,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1_920,
            totalCardioDistanceMeters: 5_000,
            cardioSegmentCount: 1
        )
        let presentation = SessionWinHeroBuilder.make(
            session: current,
            summary: built,
            completedSessions: [previous, current],
            musclesForExerciseId: { _ in [] },
            nextUp: nil
        )
        #expect(presentation.isCardioOnly)
        #expect(presentation.volumeDisplay(unit: .pounds) == "32:00")
        #expect(presentation.deltaCaption(unit: .pounds) == "+2:00 vs last Morning Run")
        #expect(presentation.deltaCaption(unit: .kilograms) == "+2:00 vs last Morning Run")
        #expect(!presentation.deltaCaption(unit: .pounds).localizedCaseInsensitiveContains("volume"))
        #expect(presentation.displayedDeltaDirection(unit: .pounds) == .up)

        let spoken = WorkoutCompletionAnnouncement.message(
            summary: built,
            hero: presentation,
            displayUnit: .pounds
        )
        #expect(spoken.contains("+2:00 vs last Morning Run"))
        #expect(!spoken.localizedCaseInsensitiveContains("same volume"))
    }

    @Test func cardioOnly_ignoresPriorSessionWithoutCardio() {
        let strengthPrior = completedSession(
            name: "Morning Run",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 100, reps: 10)]
        )
        let current = cardioSession(name: "Morning Run", endedAt: 1_700_100_000, durationSeconds: 1_800)
        let built = WorkoutCompletionSummary(
            id: current.id,
            workoutName: "Morning Run",
            durationSeconds: 1_800,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1_800,
            totalCardioDistanceMeters: 5_000,
            cardioSegmentCount: 1
        )
        let presentation = SessionWinHeroBuilder.make(
            session: current,
            summary: built,
            completedSessions: [strengthPrior, current],
            musclesForExerciseId: { _ in [] },
            nextUp: nil
        )
        #expect(presentation.deltaCaption(unit: .pounds) == "First Morning Run")
        #expect(presentation.previousCardioDurationSeconds == nil)
        #expect(!presentation.deltaCaption(unit: .pounds).contains("+30:00"))
        #expect(SessionWinHeroBuilder.previousComparableCardioSession(for: current, in: [strengthPrior, current]) == nil)
    }

    @Test func firstSession_hasNoComparablePrior() {
        let session = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 135, reps: 5)]
        )
        let presentation = hero(session: session, previous: [], volume: 675)
        #expect(presentation.volume.direction == .firstSession)
        #expect(presentation.hasComparablePrior == false)
        #expect(presentation.deltaCaption(unit: .pounds) == "First Push A")
        #expect(presentation.progressionWins.isEmpty)
        #expect(SessionWinHeroBuilder.previousComparableSession(for: session, in: [session]) == nil)
    }

    @Test func comparableSession_matchesLibraryWorkoutAndIgnoresUnrelatedDays() {
        let priorPush = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 100, reps: 8)]
        )
        let pull = completedSession(
            name: "Pull A",
            workoutId: UUID(),
            endedAt: 1_700_050_000,
            sets: [workingSet(weight: 200, reps: 5, exerciseId: pullExerciseId, exerciseName: "Barbell Row")]
        )
        let current = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 105, reps: 8)]
        )
        let match = SessionWinHeroBuilder.previousComparableSession(
            for: current,
            in: [priorPush, pull, current]
        )
        #expect(match?.id == priorPush.id)
    }

    @Test func personalRecords_excludeWarmupSets() {
        let history = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 185, reps: 5)]
        )
        let warmupOnlyHeavier = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [
                workingSet(weight: 225, reps: 5, setType: .warmup),
                workingSet(weight: 185, reps: 5)
            ]
        )
        let callouts = SessionWinHeroBuilder.prCallouts(
            in: warmupOnlyHeavier,
            completedSessions: [history, warmupOnlyHeavier]
        )
        #expect(callouts.isEmpty)

        let workingPR = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_200_000,
            sets: [
                workingSet(weight: 135, reps: 8, setType: .warmup),
                workingSet(weight: 195, reps: 5)
            ]
        )
        let hits = SessionWinHeroBuilder.prCallouts(
            in: workingPR,
            completedSessions: [history, workingPR]
        )
        #expect(!hits.isEmpty)
        #expect(hits.contains { $0.exerciseName == "Barbell Bench Press" && $0.side == nil })
        #expect(hits.allSatisfy { $0.side == nil })
    }

    @Test func progressionWins_detectHeavierLoadAndMoreReps() {
        let previous = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 135, reps: 6)]
        )
        let moreReps = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 135, reps: 8)]
        )
        let heavier = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 145, reps: 6)]
        )
        let regression = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 125, reps: 6)]
        )

        let repsWins = SessionWinHeroBuilder.progressionWins(current: moreReps, previous: previous)
        #expect(repsWins.count == 1)
        #expect(repsWins[0].detail(unit: .pounds) == "8 reps, up from 6")

        let loadWins = SessionWinHeroBuilder.progressionWins(current: heavier, previous: previous)
        #expect(loadWins.count == 1)
        #expect(loadWins[0].detail(unit: .pounds).contains("145"))
        #expect(loadWins[0].detail(unit: .kilograms).contains("kg"))
        #expect(!loadWins[0].detail(unit: .kilograms).contains("lb"))

        #expect(SessionWinHeroBuilder.progressionWins(current: regression, previous: previous).isEmpty)
        #expect(SessionWinHeroBuilder.progressionWins(current: moreReps, previous: nil).isEmpty)
    }

    @Test func unilateralPRs_areTrackedPerSideAndIgnoreWarmups() {
        let history = unilateralSession(
            endedAt: 1_700_000_000,
            entry: UnilateralSetEntry(leftWeight: 40, leftReps: 10, rightWeight: 40, rightReps: 10)
        )
        let leftPR = unilateralSession(
            endedAt: 1_700_100_000,
            entry: UnilateralSetEntry(leftWeight: 50, leftReps: 10, rightWeight: 40, rightReps: 10)
        )
        let hits = SessionWinHeroBuilder.prCallouts(
            in: leftPR,
            completedSessions: [history, leftPR]
        )
        #expect(hits.contains { $0.side == .left && $0.kind == .maxWeight })
        #expect(!hits.contains { $0.side == .right && $0.kind == .maxWeight })
        #expect(hits.contains { $0.displayLine.contains("Left") })

        let warmupLeft = unilateralSession(
            endedAt: 1_700_200_000,
            entry: UnilateralSetEntry(leftWeight: 80, leftReps: 8, rightWeight: 80, rightReps: 8),
            setType: .warmup
        )
        let warmupHits = SessionWinHeroBuilder.prCallouts(
            in: warmupLeft,
            completedSessions: [history, warmupLeft]
        )
        #expect(warmupHits.isEmpty)
    }

    @Test func muscleStimulus_countsWorkingSetsAndVolumeByMuscle() {
        let session = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [
                workingSet(weight: 100, reps: 10, setType: .warmup),
                workingSet(weight: 135, reps: 8),
                workingSet(weight: 135, reps: 8)
            ]
        )
        let recap = SessionWinHeroBuilder.muscleStimulus(in: session) { id in
            id == benchId ? [.chest, .triceps] : []
        }
        #expect(recap.contains { $0.muscle == .chest && $0.workingSets == 2 && $0.volumePounds == 2_160 })
        #expect(recap.contains { $0.muscle == .triceps && $0.workingSets == 2 })
        #expect(!recap.contains { $0.workingSets == 3 })

        let presentation = SessionWinHeroBuilder.make(
            session: session,
            summary: summary(for: session, volume: 2_160, sets: 2),
            completedSessions: [session],
            musclesForExerciseId: { id in id == benchId ? [.chest] : [] },
            nextUp: nil
        )
        #expect(presentation.muscleStimulus.first?.muscle == .chest)
        #expect(presentation.muscleLine(presentation.muscleStimulus[0], unit: .pounds).contains("2 sets"))
        #expect(presentation.muscleLine(presentation.muscleStimulus[0], unit: .kilograms).contains("kg"))
    }

    @Test func nextUp_picksFirstScheduledWorkoutAndOmitsWhenNone() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        let later = calendar.date(byAdding: .day, value: 3, to: now)!

        let preview = SessionWinHeroBuilder.nextUp(
            from: [
                SessionWinScheduleDay(date: tomorrow, workoutName: nil),
                SessionWinScheduleDay(date: later, workoutName: "Pull A")
            ],
            calendar: calendar,
            locale: Locale(identifier: "en_US"),
            now: now
        )
        #expect(preview?.workoutName == "Pull A")
        #expect(preview?.dayLabel == "Sat, Dec 26")

        let tomorrowPreview = SessionWinHeroBuilder.nextUp(
            from: [SessionWinScheduleDay(date: tomorrow, workoutName: "Pull A")],
            calendar: calendar,
            locale: Locale(identifier: "en_US"),
            now: now
        )
        #expect(tomorrowPreview?.dayLabel == "Tomorrow")

        #expect(
            SessionWinHeroBuilder.nextUp(
                from: [SessionWinScheduleDay(date: tomorrow, workoutName: nil)],
                calendar: calendar,
                now: now
            ) == nil
        )
        #expect(SessionWinHeroBuilder.nextUp(from: [], calendar: calendar, now: now) == nil)
    }

    @Test func announcement_includesDeltaAndNextUp() {
        let session = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [workingSet(weight: 100, reps: 10)]
        )
        let previous = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_000_000,
            sets: [workingSet(weight: 90, reps: 10)]
        )
        let builtSummary = summary(for: session, volume: 1_000, sets: 1)
        let presentation = SessionWinHeroBuilder.make(
            session: session,
            summary: builtSummary,
            completedSessions: [previous, session],
            musclesForExerciseId: { _ in [.chest] },
            nextUp: SessionWinNextUp(workoutName: "Pull A", date: Date(), dayLabel: "Tomorrow")
        )
        let spoken = WorkoutCompletionAnnouncement.message(
            summary: builtSummary,
            hero: presentation,
            displayUnit: .pounds
        )
        #expect(spoken.contains("Workout complete"))
        #expect(spoken.contains("+100 lb vs last Push A"))
        #expect(spoken.contains("Next up Pull A, Tomorrow"))
    }

    @Test func skipCaption_surfacesOnHeroAndAnnouncement() {
        let pair = workingSet(weight: 135, reps: 5)
        let session = completedSession(
            name: "Push A",
            workoutId: pushAId,
            endedAt: 1_700_100_000,
            sets: [pair]
        )
        let skip = ExerciseSkipRecord(
            sessionID: session.id,
            exerciseID: benchId,
            workoutExerciseRowID: pair.0.id,
            reason: .time,
            endedEarly: true,
            loggedSetCount: 1
        )
        let presentation = SessionWinHeroBuilder.make(
            session: session,
            summary: summary(for: session, volume: 675, sets: 1),
            completedSessions: [session],
            musclesForExerciseId: { _ in [.chest] },
            nextUp: nil,
            skipRecords: [skip]
        )
        #expect(presentation.skipCaption == "Ended Barbell Bench Press early · Time")

        let spoken = WorkoutCompletionAnnouncement.message(
            summary: summary(for: session, volume: 675, sets: 1),
            hero: presentation,
            displayUnit: .pounds
        )
        #expect(spoken.contains("Ended Barbell Bench Press early · Time"))

        let quiet = SessionWinHeroBuilder.make(
            session: session,
            summary: summary(for: session, volume: 675, sets: 1),
            completedSessions: [session],
            musclesForExerciseId: { _ in [.chest] },
            nextUp: nil
        )
        #expect(quiet.skipCaption == nil)
    }

    // MARK: - Fixtures

    private let pushAId = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let benchId = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let pullExerciseId = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
    private let curlId = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!

    private func hero(
        session: WorkoutSession,
        previous: [WorkoutSession],
        volume: Double
    ) -> SessionWinHeroPresentation {
        SessionWinHeroBuilder.make(
            session: session,
            summary: summary(for: session, volume: volume, sets: session.exerciseLogs.flatMap(\.loggedSets).filter(\.countsTowardVolumeTotals).count),
            completedSessions: previous + [session],
            musclesForExerciseId: { _ in [.chest] },
            nextUp: nil
        )
    }

    private func summary(for session: WorkoutSession, volume: Double, sets: Int) -> WorkoutCompletionSummary {
        WorkoutCompletionSummary(
            id: session.id,
            workoutName: session.workout.name,
            durationSeconds: 2_700,
            totalSets: sets,
            totalVolumePounds: volume,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 0,
            totalCardioDistanceMeters: 0,
            cardioSegmentCount: 0
        )
    }

    private func workingSet(
        weight: Double,
        reps: Int,
        setType: ExerciseSetType = .working,
        exerciseId: UUID? = nil,
        exerciseName: String = "Barbell Bench Press"
    ) -> (WorkoutExercise, LoggedSet) {
        let id = exerciseId ?? benchId
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: id, nameAtTimeOfLog: exerciseName))
        )
        let set = LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: Date(timeIntervalSince1970: 1_700_000_100),
            setType: setType
        )
        return (exercise, set)
    }

    private func completedSession(
        name: String,
        workoutId: UUID,
        endedAt: TimeInterval,
        sets: [(WorkoutExercise, LoggedSet)]
    ) -> WorkoutSession {
        let exercise = sets[0].0
        let logs = [
            ExerciseLog(
                id: UUID(),
                workoutExercise: exercise,
                loggedSets: sets.map(\.1)
            )
        ]
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: workoutId, name: name, exercises: [exercise]),
            startTime: Date(timeIntervalSince1970: endedAt - 1_800),
            endTime: Date(timeIntervalSince1970: endedAt),
            exerciseLogs: logs,
            sessionPlanOrigin: .workout(workoutId)
        )
    }

    private func cardioSession(
        name: String,
        endedAt: TimeInterval,
        durationSeconds: Int
    ) -> WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Treadmill"))
        )
        let set = LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: Date(timeIntervalSince1970: endedAt - 60),
            setType: .steadyState,
            cardioMetrics: CardioMetrics(durationSec: durationSeconds, distanceM: 5_000)
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: [exercise]),
            startTime: Date(timeIntervalSince1970: endedAt - TimeInterval(durationSeconds)),
            endTime: Date(timeIntervalSince1970: endedAt),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: exercise,
                    loggedSets: [set]
                )
            ]
        )
    }

    private func unilateralSession(
        endedAt: TimeInterval,
        entry: UnilateralSetEntry,
        setType: ExerciseSetType = .working
    ) -> WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: curlId, nameAtTimeOfLog: "Single-Arm Curl"))
        )
        let set = LoggedSet(
            id: UUID(),
            weight: entry.representativeWeight,
            reps: entry.representativeReps,
            restTime: 60,
            timestamp: Date(timeIntervalSince1970: endedAt - 60),
            setType: setType,
            unilateral: entry
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: pushAId, name: "Arms", exercises: [exercise]),
            startTime: Date(timeIntervalSince1970: endedAt - 1_800),
            endTime: Date(timeIntervalSince1970: endedAt),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: exercise,
                    loggedSets: [set],
                    isUnilateral: true
                )
            ]
        )
    }
}
