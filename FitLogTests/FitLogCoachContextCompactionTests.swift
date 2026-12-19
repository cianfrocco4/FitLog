//
//  FitLogCoachContextCompactionTests.swift
//  FitLogTests
//
//  V2 coach snapshot compaction: date-stable prefix, volatile tail, and whole-line budget.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct FitLogCoachContextCompactionTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()

    @Test func legacySnapshot_stillIncludesGeneratedDateAndTruncationMarkerPath() throws {
        let dataVM = try makeManager()
        seedRealisticUser(dataVM)
        let snapshot = dataVM.coachDataContextSnapshot()
        #expect(snapshot.contains("Generated (device local date):"))
        #expect(snapshot.contains("## Training program"))
        #expect(!snapshot.contains("As of "))
    }

    @Test func stablePrefix_isByteIdenticalAcrossTurnsAndCalendarDays() throws {
        let dataVM = try makeManager()
        seedRealisticUser(dataVM)

        let day1 = date(year: 2026, month: 12, day: 19, hour: 9)
        let day2 = date(year: 2026, month: 12, day: 20, hour: 18)

        let first = dataVM.coachDataContextSnapshotV2(now: day1, calendar: calendar)
        let secondTurn = dataVM.coachDataContextSnapshotV2(now: day1, calendar: calendar)
        let nextDay = dataVM.coachDataContextSnapshotV2(now: day2, calendar: calendar)

        #expect(first.stablePrefix == secondTurn.stablePrefix)
        #expect(first.stablePrefix == nextDay.stablePrefix)
        #expect(first.volatileTail != nextDay.volatileTail)
        #expect(first.stablePrefix.contains("Generated (device local date):") == false)
        #expect(first.stablePrefix.contains("2026-12-19") == false)
        #expect(first.stablePrefix.contains("2026-12-20") == false)
        #expect(first.volatileTail.contains("As of 2026-12-19"))
        #expect(nextDay.volatileTail.contains("As of 2026-12-20"))
        #expect(first.volatileTail.contains("sessions last 7d:"))
        #expect(nextDay.volatileTail.contains("today:"))
    }

    @Test func compactProgramAndWorkouts_omitAnchorDefaultRestAndRepeatedMuscles() throws {
        let dataVM = try makeManager()
        seedRealisticUser(dataVM)
        let payload = dataVM.coachDataContextSnapshotV2(
            now: date(year: 2026, month: 12, day: 19, hour: 12),
            calendar: calendar
        )

        #expect(payload.stablePrefix.contains("Split: Upper A → Lower A | 4x/wk | Mon, Wed, Fri, Sat"))
        #expect(payload.stablePrefix.contains("anchor") == false)
        #expect(payload.stablePrefix.contains("Overrides:") == false)
        #expect(payload.stablePrefix.contains("Upper A (4): Bench Press 4x6; Incline DB Press 3x10 r60; Barbell Row 4x8; [slot: Rear Delt -> Rear Delts, Isolation] 3x12"))
        #expect(payload.stablePrefix.contains("r90") == false)
        #expect(payload.stablePrefix.contains("Lower A (1): Back Squat 4x5 r120"))
        #expect(payload.stablePrefix.contains("Muscles: Chest, Triceps, Upper Chest, Front Delts, Lats, Upper Back, Rear Delts"))
        #expect(payload.stablePrefix.contains("Dec 16 Upper A 18 sets"))
        #expect(payload.stablePrefix.contains("Dec 16 Upper A 18 sets,") == false)
        #expect(payload.stablePrefix.contains("Upper A: 1x in 14d, avg 18 sets"))
        #expect(payload.stablePrefix.contains("Lower A: 2x in 14d, avg 16 sets"))
    }

    @Test func heavyFixture_capsStablePrefixWithWholeLineWorkoutOmission() throws {
        let dataVM = try makeManager()
        seedHeavyUser(dataVM, workoutCount: 16, exercisesPerWorkout: 12)

        let uncapped = dataVM.coachDataContextSnapshotV2(
            maxStableCharacters: 100_000,
            now: date(year: 2026, month: 12, day: 19, hour: 12),
            calendar: calendar
        )
        let capped = dataVM.coachDataContextSnapshotV2(
            maxStableCharacters: 6_000,
            now: date(year: 2026, month: 12, day: 19, hour: 12),
            calendar: calendar
        )

        #expect(uncapped.stablePrefix.count > 6_000)
        #expect(capped.stablePrefix.count <= 6_000)
        #expect(capped.stablePrefix.contains("more workouts omitted)"))
        #expect(capped.stablePrefix.contains("(+"))

        let uncappedLines = Set(uncapped.stablePrefix.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        let cappedLines = capped.stablePrefix.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for line in cappedLines {
            if line.hasPrefix("(+"), line.hasSuffix("more workouts omitted)") {
                continue
            }
            #expect(uncappedLines.contains(line), "Truncation cut a line mid-way: \(line)")
        }

        let omittedLine = try #require(cappedLines.first { $0.contains("more workouts omitted") })
        #expect(omittedLine.range(of: #"^\(\+\d+ more workouts omitted\)$"#, options: .regularExpression) != nil)
    }

    @Test func goldenSnapshot_realisticFixtureUser() throws {
        let dataVM = try makeManager()
        seedRealisticUser(dataVM)
        let payload = dataVM.coachDataContextSnapshotV2(
            now: date(year: 2026, month: 12, day: 19, hour: 12),
            calendar: calendar
        )
        #expect(payload.stablePrefix == Self.realisticGoldenStablePrefix)
        #expect(payload.volatileTail.hasPrefix("As of 2026-12-19; today: "))
        #expect(payload.volatileTail.contains("sessions last 7d:"))
    }

    // MARK: - Fixtures

    private static let realisticGoldenStablePrefix = """
    # Carbide snapshot
    Split: Upper A → Lower A | 4x/wk | Mon, Wed, Fri, Sat
    Library: 4 exercises (0 custom)
    ## Workouts (2)
    Upper A (4): Bench Press 4x6; Incline DB Press 3x10 r60; Barbell Row 4x8; [slot: Rear Delt -> Rear Delts, Isolation] 3x12
    Muscles: Chest, Triceps, Upper Chest, Front Delts, Lats, Upper Back, Rear Delts
    Lower A (1): Back Squat 4x5 r120
    Muscles: Quads, Glutes
    ## Recent
    Dec 16 Upper A 18 sets
    Dec 14 Lower A 16 sets
    Dec 12 Upper A 20 sets
    ## Prior
    Lower A: 2x in 14d, avg 16 sets
    Upper A: 1x in 14d, avg 18 sets
    """

    private func makeManager() throws -> DataManager {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)
        return dataVM
    }

    private func seedRealisticUser(_ dataVM: DataManager) {
        let bench = Exercise(id: UUID(), name: "Bench Press", description: "", targetedMuscles: [.chest, .triceps])
        let incline = Exercise(id: UUID(), name: "Incline DB Press", description: "", targetedMuscles: [.upperChest, .frontDelts])
        let row = Exercise(id: UUID(), name: "Barbell Row", description: "", targetedMuscles: [.lats, .upperBack])
        let squat = Exercise(id: UUID(), name: "Back Squat", description: "", targetedMuscles: [.quads, .glutes])
        dataVM.globalExercises = [bench, incline, row, squat]

        let upper = Workout(
            id: UUID(),
            name: "Upper A",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "6"),
                WorkoutExercise(id: UUID(), exercise: incline, defaultRestTime: 60, recommendedSets: 3, recommendedReps: "10"),
                WorkoutExercise(id: UUID(), exercise: row, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "8"),
                WorkoutExercise(
                    id: UUID(),
                    resolution: .flexible(
                        SlotBlueprint(
                            label: "Rear Delt",
                            targetedMuscles: [.rearDelts],
                            exerciseRole: .isolation,
                            defaultExerciseId: nil,
                            defaultRestTime: 90,
                            recommendedSets: 3,
                            recommendedReps: "12"
                        )
                    ),
                    defaultRestTime: 90,
                    recommendedSets: 3,
                    recommendedReps: "12"
                )
            ]
        )
        let lower = Workout(
            id: UUID(),
            name: "Lower A",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: squat, defaultRestTime: 120, recommendedSets: 4, recommendedReps: "5")
            ]
        )
        dataVM.userWorkouts = [upper, lower]
        dataVM.trainingProgram = TrainingProgramState(
            cycleEntries: [.workout(upper.id), .workout(lower.id)],
            sessionsPerWeek: 4,
            preferredWeekdays: [2, 4, 6, 7],
            anchorDayKey: "2026-12-01",
            dayOverrides: [:],
            weekOverrides: [:]
        )

        dataVM.completedSessions = [
            makeSession(workout: upper, end: date(year: 2026, month: 12, day: 16, hour: 18), sets: 18),
            makeSession(workout: lower, end: date(year: 2026, month: 12, day: 14, hour: 18), sets: 16),
            makeSession(workout: upper, end: date(year: 2026, month: 12, day: 12, hour: 18), sets: 20),
            makeSession(workout: lower, end: date(year: 2026, month: 12, day: 10, hour: 18), sets: 15),
            makeSession(workout: upper, end: date(year: 2026, month: 12, day: 8, hour: 18), sets: 18),
            makeSession(workout: lower, end: date(year: 2026, month: 12, day: 5, hour: 18), sets: 17)
        ]
    }

    private func seedHeavyUser(_ dataVM: DataManager, workoutCount: Int, exercisesPerWorkout: Int) {
        var exercises: [Exercise] = []
        for index in 1...exercisesPerWorkout {
            exercises.append(
                Exercise(
                    id: UUID(),
                    name: "Heavy Compound Movement \(index) With Extra Long Label",
                    description: "",
                    targetedMuscles: [.chest, .triceps, .frontDelts]
                )
            )
        }
        dataVM.globalExercises = exercises

        var workouts: [Workout] = []
        for workoutIndex in 1...workoutCount {
            let rows = exercises.enumerated().map { offset, exercise in
                WorkoutExercise(
                    id: UUID(),
                    exercise: exercise,
                    defaultRestTime: offset.isMultiple(of: 2) ? 90 : 75,
                    recommendedSets: 4,
                    recommendedReps: "8-12"
                )
            }
            workouts.append(Workout(id: UUID(), name: "Template \(workoutIndex) Long Split Day", exercises: rows))
        }
        dataVM.userWorkouts = workouts
        dataVM.trainingProgram = TrainingProgramState(
            cycleEntries: workouts.map { .workout($0.id) },
            sessionsPerWeek: 5,
            preferredWeekdays: [2, 3, 4, 5, 6],
            anchorDayKey: "2026-12-01",
            dayOverrides: [:],
            weekOverrides: [:]
        )
        dataVM.completedSessions = []
    }

    private func makeSession(workout: Workout, end: Date, sets: Int) -> WorkoutSession {
        let logged = (0..<sets).map { index in
            LoggedSet(
                id: UUID(),
                weight: 100,
                reps: 5,
                restTime: 90,
                timestamp: end.addingTimeInterval(TimeInterval(index)),
                setType: .working
            )
        }
        let row = workout.exercises[0]
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: end.addingTimeInterval(-3600),
            endTime: end,
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: row, loggedSets: logged)
            ]
        )
    }

    private func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
