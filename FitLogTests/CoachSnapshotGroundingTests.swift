//
//  CoachSnapshotGroundingTests.swift
//  FitLogTests
//
//  v1.3 Coach snapshot grounding: exercise UUIDs, session loads, mesocycle dayKeys.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct CoachSnapshotGroundingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 1
        return calendar
    }()

    private let benchId = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let inclineId = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let rowId = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
    private let squatId = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
    private let flyId = UUID(uuidString: "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE")!
    private let ohpId = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!

    @Test func serializedSnapshot_includesVerifiedUUIDsSessionLoadsAndISODayKeys() throws {
        let dataVM = try makeManager()
        let fixture = seedGroundedUser(dataVM)
        let payload = snapshot(dataVM, session: fixture.session)
        let grounding = try #require(CoachSnapshotGroundingCodec.parse(payload.volatileTail))

        #expect(payload.volatileTail.contains(CoachSnapshotGroundingCodec.sectionHeader))
        #expect(grounding.catalog.contains(where: { $0.exerciseId == benchId }))
        #expect(grounding.catalog.contains(where: { $0.exerciseId == squatId }))
        for ref in grounding.catalog + grounding.swapCandidates {
            #expect(dataVM.globalExercises.contains(where: { $0.id == ref.exerciseId }))
            #expect(payload.volatileTail.contains(ref.exerciseId.uuidString))
        }

        let loads = try #require(grounding.activeSessionLoads)
        let benchLoad = try #require(loads.first(where: { $0.exerciseId == benchId }))
        #expect(benchLoad.workingWeightLb == 185)
        #expect(benchLoad.workingSets == 2)
        #expect(benchLoad.reps == 6)
        #expect(benchLoad.targetReps == "6")
        #expect(payload.volatileTail.contains("w=185"))
        #expect(payload.volatileTail.contains("w=135") == false)

        let days = try #require(grounding.mesocycleDays)
        #expect(days.count == 7)
        #expect(days.map(\.dayIndex) == [0, 1, 2, 3, 4, 5, 6])
        for day in days {
            #expect(CoachActionPOSIX.isValidISODayKey(day.dayKey))
            #expect((0...6).contains(day.dayIndex))
            #expect(payload.volatileTail.contains(day.dayKey))
        }
        #expect(days.contains(where: { $0.dayKey == "2026-12-19" && $0.isRestDay == false }))
        let unscheduled = try #require(days.first(where: { $0.dayKey == "2026-12-13" }))
        #expect(unscheduled.focusLabel == "Off")
        #expect(unscheduled.isRestDay == false)
        #expect(payload.volatileTail.contains("Meso: 0|2026-12-13|Off|rest=0|"))
    }

    @Test func frozenPastDayAndOverrideWorkout_followPlanCalendarAndCatalog() throws {
        let dataVM = try makeManager()
        _ = seedGroundedUser(dataVM)
        let ohp = try #require(dataVM.globalExercises.first(where: { $0.id == ohpId }))
        let overrideWorkout = Workout(
            id: UUID(uuidString: "ABCDABCD-ABCD-ABCD-ABCD-ABCDABCDABCD")!,
            name: "Override Push",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: ohp, defaultRestTime: 90, recommendedSets: 3, recommendedReps: "8")
            ]
        )
        dataVM.userWorkouts.append(overrideWorkout)

        var program = dataVM.trainingProgram
        program.frozenCalendarDays["2026-12-18"] = FrozenPlanDay(
            kind: .workout,
            workoutRef: .workout(dataVM.userWorkouts[1].id)
        )
        program.dayOverrides["2026-12-19"] = ScheduleDayOverride(
            intent: .workout,
            planRef: .workout(overrideWorkout.id)
        )
        dataVM.trainingProgram = program

        let payload = snapshot(dataVM, session: nil)
        let grounding = try #require(CoachSnapshotGroundingCodec.parse(payload.volatileTail))
        let friday = try #require(grounding.mesocycleDays?.first(where: { $0.dayKey == "2026-12-18" }))
        #expect(friday.isRestDay == false)
        #expect(friday.focusLabel == "Lower A")
        #expect(friday.exerciseIds.contains(squatId))

        let saturday = try #require(grounding.mesocycleDays?.first(where: { $0.dayKey == "2026-12-19" }))
        #expect(saturday.focusLabel == "Override Push")
        #expect(saturday.exerciseIds.contains(ohpId))
        #expect(grounding.catalog.contains(where: { $0.exerciseId == ohpId }))
        #expect(grounding.todayExerciseIds.contains(ohpId))
    }

    @Test func snapshotGrounding_passesValidatorAndRejectsAbsurdLoadJump() throws {
        let dataVM = try makeManager()
        let fixture = seedGroundedUser(dataVM)
        let payload = snapshot(dataVM, session: fixture.session)
        let grounding = try #require(CoachSnapshotGroundingCodec.parse(payload.volatileTail))
        let context = validationContext(from: grounding, dataVM: dataVM)

        let swapTo = try #require(grounding.swapCandidates.first?.exerciseId ?? grounding.catalog.first(where: { $0.exerciseId != benchId })?.exerciseId)
        let swap = CoachActionProposal(
            title: "Swap bench",
            detail: "Shoulder-friendly",
            payload: .swapExercise(
                SwapExercisePayload(
                    targetScope: .activeSession,
                    fromExerciseId: benchId,
                    toExerciseId: swapTo
                )
            )
        )
        guard case .accepted(let swapCard) = CoachActionValidator.validate(swap, context: context) else {
            Issue.record("Expected snapshot-grounded swap to validate")
            return
        }
        #expect(swapCard.state == .ready)

        let benchLoad = try #require(grounding.activeSessionLoads?.first(where: { $0.exerciseId == benchId }))
        let current = try #require(benchLoad.workingWeightLb)
        let safeTarget = current + 5
        let adjustment = CoachActionProposal(
            title: "Nudge bench",
            detail: "Small increase",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: benchId,
                    targetWeightLb: safeTarget,
                    targetReps: 6,
                    targetSets: 3,
                    reason: "Last working sets stayed crisp"
                )
            )
        )
        guard case .accepted(let adjustmentCard) = CoachActionValidator.validate(adjustment, context: context) else {
            Issue.record("Expected snapshot-grounded adjustment to validate")
            return
        }
        #expect(adjustmentCard.state == .ready)
        #expect(adjustmentCard.diff?.beforeSummary.contains("185") == true)

        let absurd = CoachActionProposal(
            title: "Jump bench",
            detail: "Too much",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: benchId,
                    targetWeightLb: current + 100,
                    targetReps: 6,
                    targetSets: 3,
                    reason: "Feeling strong"
                )
            )
        )
        guard case .rejected(let rejection) = CoachActionValidator.validate(absurd, context: context) else {
            Issue.record("Expected absurd load jump relative to snapshot working load to be rejected")
            return
        }
        #expect(rejection.reason == .unsafeLoadJump)

        let saturday = try #require(grounding.mesocycleDays?.first(where: { $0.dayKey == "2026-12-19" }))
        let meso = CoachActionProposal(
            title: "Rename Saturday",
            detail: "Keep the label honest",
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(
                    dayKey: saturday.dayKey,
                    dayIndex: saturday.dayIndex,
                    operation: .renameFocus,
                    newFocusLabel: "Upper Strength"
                )
            )
        )
        guard case .accepted(let mesoCard) = CoachActionValidator.validate(meso, context: context) else {
            Issue.record("Expected snapshot dayKey/dayIndex to validate")
            return
        }
        #expect(mesoCard.state == .ready)
    }

    @Test func largeLibraryAndFullMesocycle_stayInsidePR92Budget() throws {
        let dataVM = try makeManager()
        seedHeavyGroundedUser(dataVM)
        let session = dataVM.sessionStore.loadActiveSession()
        let now = date(year: 2026, month: 12, day: 19, hour: 12)

        let payload = dataVM.coachDataContextSnapshotV2(
            maxStableCharacters: 6_000,
            now: now,
            calendar: calendar,
            activeSession: session
        )
        let uncapped = dataVM.coachDataContextSnapshotV2(
            maxStableCharacters: 100_000,
            now: now,
            calendar: calendar,
            activeSession: session
        )

        #expect(payload.stablePrefix.count <= 6_000)
        #expect(payload.stablePrefix == uncapped.stablePrefix || payload.stablePrefix.count <= 6_000)
        #expect(payload.volatileTail.contains(CoachSnapshotGroundingCodec.sectionHeader))

        let grounding = try #require(CoachSnapshotGroundingCodec.parse(payload.volatileTail))
        #expect((grounding.mesocycleDays ?? []).count == 7)
        #expect(grounding.swapCandidates.count <= CoachSnapshotBuilder.maxSwapCandidates)
        #expect(grounding.catalog.count <= CoachSnapshotBuilder.maxCatalogExercises)
        #expect((grounding.activeSessionLoads ?? []).isEmpty == false)

        let groundingText = payload.volatileTail.split(separator: "\n", omittingEmptySubsequences: false)
            .drop(while: { $0 != CoachSnapshotGroundingCodec.sectionHeader })
            .joined(separator: "\n")
        #expect(groundingText.count <= CoachSnapshotBuilder.defaultMaxGroundingCharacters)

        let serialized = payload.stablePrefix + "\n" + payload.volatileTail
        #expect(serialized.count <= 8_200)
        #expect(dataVM.globalExercises.count >= 200)
    }

    @Test func missingSessionAndMesocycle_omitSectionsWithoutFabricatingIdsOrLoads() throws {
        let dataVM = try makeManager()
        dataVM.globalExercises = [
            Exercise(id: benchId, name: "Bench Press", description: "", targetedMuscles: [.chest, .triceps])
        ]
        dataVM.userWorkouts = []
        dataVM.trainingProgram = TrainingProgramState.empty(anchorDayKey: "2026-12-01")
        dataVM.completedSessions = []
        dataVM.dynamicProgramState = nil

        let payload = snapshot(dataVM, session: nil)
        #expect(payload.volatileTail.contains("Sess:") == false)
        #expect(payload.volatileTail.contains("Meso:") == false)
        #expect(payload.volatileTail.contains("w=") == false)

        if let grounding = CoachSnapshotGroundingCodec.parse(payload.volatileTail) {
            #expect(grounding.activeSessionLoads == nil)
            #expect(grounding.mesocycleDays == nil)
            #expect(grounding.catalog.isEmpty)
            #expect(grounding.swapCandidates.isEmpty)
            for ref in grounding.catalog {
                #expect(ref.exerciseId == benchId)
            }
        } else {
            #expect(payload.volatileTail.contains(CoachSnapshotGroundingCodec.sectionHeader) == false)
        }

        let fabricated = UUID(uuidString: "12345678-1234-1234-1234-1234567890AB")!
        #expect(payload.volatileTail.contains(fabricated.uuidString) == false)
        #expect(payload.volatileTail.contains(benchId.uuidString) == false)
    }

    @Test func existingCompactionContracts_remainIntactWithGroundingPresent() throws {
        let dataVM = try makeManager()
        _ = seedGroundedUser(dataVM)
        let day1 = date(year: 2026, month: 12, day: 19, hour: 9)
        let day2 = date(year: 2026, month: 12, day: 20, hour: 18)
        let first = dataVM.coachDataContextSnapshotV2(now: day1, calendar: calendar)
        let nextDay = dataVM.coachDataContextSnapshotV2(now: day2, calendar: calendar)

        #expect(first.stablePrefix == nextDay.stablePrefix)
        #expect(first.stablePrefix.contains("2026-12-19") == false)
        #expect(first.volatileTail.hasPrefix("As of 2026-12-19; today: "))
        #expect(nextDay.volatileTail.contains("As of 2026-12-20"))
        #expect(first.volatileTail.contains("Meso:"))
        #expect(nextDay.volatileTail.contains("Meso:"))
    }

    // MARK: - Fixtures

    private struct GroundedFixture {
        var session: WorkoutSession
    }

    private func snapshot(_ dataVM: DataManager, session: WorkoutSession?) -> CoachContextPayload {
        dataVM.coachDataContextSnapshotV2(
            now: date(year: 2026, month: 12, day: 19, hour: 12),
            calendar: calendar,
            activeSession: session
        )
    }

    private func validationContext(
        from grounding: CoachSnapshotGrounding,
        dataVM: DataManager
    ) -> CoachActionValidationContext {
        let exercisesById = Dictionary(uniqueKeysWithValues: dataVM.globalExercises.map { ($0.id, $0) })
        let sessionSnapshots = grounding.activeSessionLoads?.map { load in
            CoachActionExerciseSnapshot(
                exerciseId: load.exerciseId,
                name: exercisesById[load.exerciseId]?.name ?? load.name,
                workingWeightLb: load.workingWeightLb,
                reps: load.reps,
                sets: max(load.workingSets, load.recommendedSets),
                recommendedReps: load.targetReps
            )
        }
        let meso = grounding.mesocycleDays?.map { day in
            CoachActionMesocycleDaySnapshot(
                dayIndex: day.dayIndex,
                dayKey: day.dayKey,
                dayName: weekdayName(day.dayIndex),
                focusLabel: day.focusLabel,
                isRestDay: day.isRestDay,
                exercises: day.exerciseIds.compactMap { id in
                    guard let exercise = exercisesById[id] else { return nil }
                    return CoachActionExerciseSnapshot(
                        exerciseId: id,
                        name: exercise.name,
                        sets: 3,
                        recommendedReps: "8-12"
                    )
                }
            )
        }
        var programDays: [String: [CoachActionExerciseSnapshot]] = [:]
        if let meso {
            for day in meso {
                if let key = day.dayKey {
                    programDays[key] = day.exercises
                }
            }
        }
        return CoachActionValidationContext(
            exercisesById: exercisesById,
            activeSessionExercises: sessionSnapshots,
            todayWorkoutExercises: sessionSnapshots,
            programDayExercisesByKey: programDays,
            mesocycleDays: meso,
            displayUnit: .pounds
        )
    }

    private func weekdayName(_ dayIndex: Int) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard names.indices.contains(dayIndex) else { return "Day" }
        return names[dayIndex]
    }

    private func makeManager() throws -> DataManager {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)
        return dataVM
    }

    @discardableResult
    private func seedGroundedUser(_ dataVM: DataManager) -> GroundedFixture {
        let bench = Exercise(id: benchId, name: "Bench Press", description: "", targetedMuscles: [.chest, .triceps])
        let incline = Exercise(id: inclineId, name: "Incline DB Press", description: "", targetedMuscles: [.upperChest, .frontDelts])
        let row = Exercise(id: rowId, name: "Barbell Row", description: "", targetedMuscles: [.lats, .upperBack])
        let squat = Exercise(id: squatId, name: "Back Squat", description: "", targetedMuscles: [.quads, .glutes])
        let fly = Exercise(id: flyId, name: "Cable Fly", description: "", targetedMuscles: [.chest])
        let ohp = Exercise(id: ohpId, name: "Barbell OHP", description: "", targetedMuscles: [.frontDelts])
        dataVM.globalExercises = [bench, incline, row, squat, fly, ohp]

        let upper = Workout(
            id: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            name: "Upper A",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "6"),
                WorkoutExercise(id: UUID(), exercise: incline, defaultRestTime: 60, recommendedSets: 3, recommendedReps: "10"),
                WorkoutExercise(id: UUID(), exercise: row, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "8")
            ]
        )
        let lower = Workout(
            id: UUID(uuidString: "66666666-7777-8888-9999-000000000000")!,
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

        let benchRow = upper.exercises[0]
        let warmup = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: date(year: 2026, month: 12, day: 19, hour: 11),
            setType: .warmup
        )
        let work1 = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 6,
            restTime: 90,
            timestamp: date(year: 2026, month: 12, day: 19, hour: 11).addingTimeInterval(120),
            setType: .working
        )
        let work2 = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 6,
            restTime: 90,
            timestamp: date(year: 2026, month: 12, day: 19, hour: 11).addingTimeInterval(240),
            setType: .working
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: upper,
            startTime: date(year: 2026, month: 12, day: 19, hour: 11),
            endTime: nil,
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: benchRow, loggedSets: [warmup, work1, work2]),
                ExerciseLog(id: UUID(), workoutExercise: upper.exercises[1], loggedSets: []),
                ExerciseLog(id: UUID(), workoutExercise: upper.exercises[2], loggedSets: [])
            ]
        )
        return GroundedFixture(session: session)
    }

    private func seedHeavyGroundedUser(_ dataVM: DataManager) {
        var exercises: [Exercise] = []
        for index in 1...220 {
            exercises.append(
                Exercise(
                    id: UUID(),
                    name: String(format: "Library Move %03d", locale: Locale(identifier: "en_US_POSIX"), index),
                    description: "",
                    targetedMuscles: index.isMultiple(of: 2) ? [.chest, .triceps] : [.quads, .glutes]
                )
            )
        }
        dataVM.globalExercises = exercises

        var workouts: [Workout] = []
        for workoutIndex in 1...8 {
            let rows = exercises.prefix(10).enumerated().map { offset, exercise in
                WorkoutExercise(
                    id: UUID(),
                    exercise: exercise,
                    defaultRestTime: 90,
                    recommendedSets: 4,
                    recommendedReps: "8"
                )
            }
            workouts.append(Workout(id: UUID(), name: "Template \(workoutIndex)", exercises: Array(rows)))
        }
        dataVM.userWorkouts = workouts
        dataVM.trainingProgram = TrainingProgramState(
            cycleEntries: workouts.map { .workout($0.id) },
            sessionsPerWeek: 6,
            preferredWeekdays: [1, 2, 3, 4, 5, 6, 7],
            anchorDayKey: "2026-12-01",
            dayOverrides: [:],
            weekOverrides: [:]
        )

        let first = workouts[0]
        let logs = first.exercises.prefix(6).map { row in
            ExerciseLog(
                id: UUID(),
                workoutExercise: row,
                loggedSets: [
                    LoggedSet(
                        id: UUID(),
                        weight: 100,
                        reps: 8,
                        restTime: 90,
                        timestamp: date(year: 2026, month: 12, day: 19, hour: 10),
                        setType: .working
                    )
                ]
            )
        }
        let session = WorkoutSession(
            id: UUID(),
            workout: first,
            startTime: date(year: 2026, month: 12, day: 19, hour: 10),
            endTime: nil,
            exerciseLogs: Array(logs)
        )
        _ = dataVM.sessionStore.upsertActiveSession(session)
        dataVM.completedSessions = []
    }

    private func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
