//
//  RepeatWorkoutTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct RepeatWorkoutTests {

    @Test func repeatingPreviousDayCreatesTodaySessionWithUnloggedPrefill() throws {
        let historicalTime = Date(timeIntervalSince1970: 1_700_000_000)
        let today = Date(timeIntervalSince1970: 1_700_100_000)
        let source = completedSession(
            name: "Push",
            ended: historicalTime,
            notes: "Felt strong",
            logs: [
                exerciseLog(
                    name: "Bench Press",
                    notes: "Pause at the chest",
                    sets: [
                        set(weight: 135, reps: 8, rest: 90, at: historicalTime, type: .warmup),
                        set(
                            weight: 185,
                            reps: 5,
                            rest: 120,
                            at: historicalTime.addingTimeInterval(90),
                            type: .working,
                            configuration: ["Grip": "Medium"],
                            dropSegments: [DropSetSegment(weight: 155, reps: 6)],
                            rpe: 8
                        )
                    ]
                )
            ],
            completedExerciseIds: [UUID()]
        )
        let repeated = WorkoutSession.repeatingFromCompletedSession(source, now: today)

        #expect(repeated.id != source.id)
        #expect(repeated.startTime == today)
        #expect(repeated.endTime == nil)
        #expect(repeated.sessionNotes.isEmpty)
        #expect(repeated.completedExerciseIds.isEmpty)
        #expect(repeated.workout.id == source.workout.id)
        #expect(repeated.workout.name == "Push")
        #expect(repeated.exerciseLogs.count == 1)

        let copy = try #require(repeated.exerciseLogs.first)
        let original = try #require(source.exerciseLogs.first)
        #expect(copy.id != original.id)
        #expect(copy.workoutExercise.id == original.workoutExercise.id)
        #expect(copy.notes.isEmpty)
        #expect(copy.loggedSets.isEmpty)
        #expect(copy.prefilledSets.count == 2)
        #expect(copy.prefilledSets[0].id != original.loggedSets[0].id)
        #expect(copy.prefilledSets[0].weight == 135)
        #expect(copy.prefilledSets[0].reps == 8)
        #expect(copy.prefilledSets[0].setType == .warmup)
        #expect(copy.prefilledSets[0].timestamp == today)
        #expect(copy.prefilledSets[1].weight == 185)
        #expect(copy.prefilledSets[1].reps == 5)
        #expect(copy.prefilledSets[1].restTime == 120)
        #expect(copy.prefilledSets[1].setType == .working)
        #expect(copy.prefilledSets[1].configuration == ["Grip": "Medium"])
        #expect(copy.prefilledSets[1].dropSegments == [DropSetSegment(weight: 155, reps: 6)])
        #expect(copy.prefilledSets[1].rpe == 8)
        #expect(copy.prefilledSets[1].timestamp == today)
        #expect(original.loggedSets[0].timestamp == historicalTime)
        #expect(original.loggedSets[1].timestamp == historicalTime.addingTimeInterval(90))
        #expect(original.notes == "Pause at the chest")
        #expect(source.sessionNotes == "Felt strong")
        #expect(source.endTime == historicalTime)
        #expect(copy.prefilledSetForUpcomingLog()?.weight == 135)

        var progressed = copy
        progressed.loggedSets = [copy.prefilledSets[0]]
        progressed.advancePrefillCursorAfterLogging()
        #expect(progressed.prefilledSetForUpcomingLog()?.weight == 185)
        progressed.loggedSets.append(copy.prefilledSets[1])
        progressed.advancePrefillCursorAfterLogging()
        #expect(progressed.prefilledSetForUpcomingLog() == nil)

        var afterDelete = copy
        afterDelete.loggedSets = [copy.prefilledSets[0], copy.prefilledSets[1]]
        afterDelete.advancePrefillCursorAfterLogging()
        afterDelete.advancePrefillCursorAfterLogging()
        afterDelete.loggedSets.removeFirst()
        #expect(afterDelete.prefilledSetForUpcomingLog() == nil)
        #expect(afterDelete.prefilledSetCursor == 2)

        let decoded = try JSONDecoder().decode(WorkoutSession.self, from: JSONEncoder().encode(repeated))
        #expect(decoded.exerciseLogs[0].loggedSets.isEmpty)
        #expect(decoded.exerciseLogs[0].prefilledSets.map(\.weight) == [135, 185])
        #expect(decoded.startTime == today)
        #expect(decoded.endTime == nil)
    }

    @Test func repeatingLeavesEmptyCardioAndCustomExercisesSafe() throws {
        let ended = Date(timeIntervalSince1970: 1_700_200_000)
        let today = Date(timeIntervalSince1970: 1_700_300_000)
        let customId = UUID()
        let cardio = LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 30,
            timestamp: ended,
            setType: .steadyState,
            cardioMetrics: CardioMetrics(durationSec: 600, distanceM: 3_000, avgHeartRate: 150, source: .timer)
        )
        let source = completedSession(
            name: "Mixed",
            ended: ended,
            logs: [
                exerciseLog(name: "My Face Pull", exerciseId: customId, sets: []),
                exerciseLog(name: "Outdoor Run", sets: [cardio]),
                exerciseLog(name: "Empty finisher", sets: [set(weight: 0, reps: 0, rest: 0, at: ended, type: .working)])
            ]
        )
        let repeated = WorkoutSession.repeatingFromCompletedSession(source, now: today)

        #expect(repeated.exerciseLogs.count == 3)
        #expect(repeated.exerciseLogs[0].loggedSets.isEmpty)
        #expect(repeated.exerciseLogs[0].prefilledSets.isEmpty)
        #expect(repeated.exerciseLogs[0].workoutExercise.snapshot?.nameAtTimeOfLog == "My Face Pull")
        #expect(repeated.exerciseLogs[0].workoutExercise.exerciseId == customId)

        let cardioPrefill = try #require(repeated.exerciseLogs[1].prefilledSets.first)
        #expect(repeated.exerciseLogs[1].loggedSets.isEmpty)
        #expect(cardioPrefill.id != cardio.id)
        #expect(cardioPrefill.cardioMetrics?.durationSec == 600)
        #expect(cardioPrefill.cardioMetrics?.distanceM == 3_000)
        #expect(cardioPrefill.cardioMetrics?.avgHeartRate == 150)
        #expect(cardioPrefill.cardioMetrics?.source == .timer)
        #expect(cardioPrefill.setType == .steadyState)
        #expect(source.exerciseLogs[1].loggedSets[0].id == cardio.id)
        #expect(source.exerciseLogs[1].loggedSets[0].timestamp == ended)
        #expect(source.exerciseLogs[1].loggedSets[0].cardioMetrics?.durationSec == 600)

        #expect(repeated.exerciseLogs[2].loggedSets.isEmpty)
        #expect(repeated.exerciseLogs[2].prefilledSets.count == 1)
        #expect(repeated.exerciseLogs[2].prefilledSets[0].weight == 0)
        #expect(repeated.exerciseLogs[2].prefilledSets[0].reps == 0)

        let empty = WorkoutSession.repeatingFromCompletedSession(
            WorkoutSession(
                id: UUID(),
                workout: Workout(id: UUID(), name: "Blank", exercises: []),
                startTime: ended.addingTimeInterval(-600),
                endTime: ended,
                exerciseLogs: []
            ),
            now: today
        )
        #expect(empty.endTime == nil)
        #expect(empty.startTime == today)
        #expect(empty.exerciseLogs.isEmpty)
        #expect(empty.id != source.id)
    }

    @Test func repeatingThroughViewModelPersistsPrefillAndDoesNotRewriteHistory() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let ended = Date(timeIntervalSince1970: 1_700_400_000)
        let today = Date(timeIntervalSince1970: 1_700_500_000)
        let historical = completedSession(
            name: "Pull",
            ended: ended,
            logs: [
                exerciseLog(
                    name: "Row",
                    sets: [set(weight: 100, reps: 10, rest: 60, at: ended, type: .working)]
                )
            ]
        )
        dataVM.appendCompletedSession(historical)
        let storedSetID = historical.exerciseLogs[0].loggedSets[0].id

        var pending: PendingWorkoutReplace?
        vm.startWorkoutRepeatingFromCompleted(historical, now: today) { pending = $0 }
        #expect(pending == nil)
        let repeatedID = try #require(vm.currentSession?.id)
        #expect(repeatedID != historical.id)
        #expect(vm.currentSession?.startTime == today)
        #expect(vm.currentSession?.endTime == nil)
        #expect(vm.currentSession?.exerciseLogs[0].loggedSets.isEmpty == true)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.first?.weight == 100)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.first?.reps == 10)

        let restored = try #require(dataVM.sessionStore.loadActiveSession())
        #expect(restored.id == repeatedID)
        #expect(restored.exerciseLogs[0].loggedSets.isEmpty)
        #expect(restored.exerciseLogs[0].prefilledSets.first?.weight == 100)
        #expect(restored.exerciseLogs[0].prefilledSets.first?.reps == 10)
        #expect(restored.exerciseLogs[0].prefilledSets.first?.id != storedSetID)
        #expect(restored.exerciseLogs[0].prefilledSetCursor == 0)

        #expect(vm.logSet(exerciseIndex: 0, weight: 100, reps: 10, restTime: 60))
        let afterLog = try #require(dataVM.sessionStore.loadActiveSession())
        #expect(afterLog.exerciseLogs[0].loggedSets.count == 1)
        #expect(afterLog.exerciseLogs[0].prefilledSetCursor == 1)
        #expect(afterLog.exerciseLogs[0].prefilledSetForUpcomingLog() == nil)

        let savedHistory = try #require(dataVM.completedSessions.first { $0.id == historical.id })
        #expect(savedHistory.endTime == ended)
        #expect(savedHistory.exerciseLogs[0].loggedSets[0].id == storedSetID)
        #expect(savedHistory.exerciseLogs[0].loggedSets[0].timestamp == ended)
        #expect(savedHistory.exerciseLogs[0].loggedSets[0].weight == 100)
        #expect(savedHistory.exerciseLogs[0].prefilledSets.isEmpty)
    }

    @Test func repeatingWhileAnotherWorkoutIsActiveAsksBeforeReplacing() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let ended = Date(timeIntervalSince1970: 1_700_600_000)
        let today = Date(timeIntervalSince1970: 1_700_700_000)
        let historical = completedSession(
            name: "Legs",
            ended: ended,
            logs: [exerciseLog(name: "Squat", sets: [set(weight: 225, reps: 5, rest: 180, at: ended, type: .working)])]
        )
        dataVM.appendCompletedSession(historical)

        let otherExercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Curl")),
            recommendedSets: 3,
            recommendedReps: "12"
        )
        let other = Workout(id: UUID(), name: "Arms", exercises: [otherExercise])
        vm.startWorkout(other)
        let activeID = try #require(vm.currentSession?.id)

        var pending: PendingWorkoutReplace?
        vm.startWorkoutRepeatingFromCompleted(historical, now: today) { pending = $0 }
        let confirmation = try #require(pending)
        #expect(confirmation.repeatsAsPrefill)
        #expect(confirmation.workout.name == "Legs")
        #expect(vm.currentSession?.id == activeID)
        #expect(confirmation.resumedSession?.exerciseLogs[0].loggedSets.isEmpty == true)
        #expect(confirmation.resumedSession?.exerciseLogs[0].prefilledSets.first?.weight == 225)
        #expect(dataVM.completedSessions.contains { $0.id == historical.id && $0.endTime == ended })

        vm.stopThenApplyResumedSession(try #require(confirmation.resumedSession))
        #expect(vm.currentSession?.id == confirmation.resumedSession?.id)
        #expect(vm.currentSession?.id != activeID)
        #expect(vm.currentSession?.startTime == today)
        #expect(vm.currentSession?.exerciseLogs[0].loggedSets.isEmpty == true)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.first?.reps == 5)

        let savedHistory = try #require(dataVM.completedSessions.first { $0.id == historical.id })
        #expect(savedHistory.endTime == ended)
        #expect(savedHistory.exerciseLogs[0].loggedSets[0].weight == 225)
        #expect(savedHistory.exerciseLogs[0].loggedSets[0].timestamp == ended)
        #expect(dataVM.completedSessions.contains { $0.id == activeID && $0.endTime != nil })
    }

    @Test func repeatingTheWorkoutAlreadyInProgressDoesNotReplaceIt() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let ended = Date(timeIntervalSince1970: 1_700_800_000)
        let historical = completedSession(
            name: "Push",
            ended: ended,
            logs: [exerciseLog(name: "Bench Press", sets: [set(weight: 135, reps: 8, rest: 90, at: ended, type: .working)])]
        )
        dataVM.appendCompletedSession(historical)
        vm.startWorkout(historical.workout, sessionPlanOrigin: historical.sessionPlanOrigin)
        let activeID = try #require(vm.currentSession?.id)

        var pending: PendingWorkoutReplace?
        vm.startWorkoutRepeatingFromCompleted(historical, now: Date(timeIntervalSince1970: 1_700_900_000)) {
            pending = $0
        }
        #expect(pending == nil)
        #expect(vm.currentSession?.id == activeID)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.isEmpty == true)
        #expect(dataVM.completedSessions.first { $0.id == historical.id }?.endTime == ended)
    }

    @Test func normalLoggedSetsStillRoundTripWithoutAPrefill() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        vm.startWorkout(Workout(id: UUID(), name: "Push", exercises: [exercise]))
        #expect(vm.logSet(exerciseIndex: 0, weight: 95, reps: 10, restTime: 60))

        let restored = try #require(dataVM.sessionStore.loadActiveSession())
        #expect(restored.exerciseLogs[0].loggedSets.count == 1)
        #expect(restored.exerciseLogs[0].loggedSets[0].weight == 95)
        #expect(restored.exerciseLogs[0].loggedSets[0].reps == 10)
        #expect(restored.exerciseLogs[0].prefilledSets.isEmpty)
    }

    @Test func completingRepeatedSessionClearsPrefillTemplates() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { vm.cancelWorkout() }

        let ended = Date(timeIntervalSince1970: 1_701_000_000)
        let today = Date(timeIntervalSince1970: 1_701_100_000)
        let historical = completedSession(
            name: "Push",
            ended: ended,
            logs: [
                exerciseLog(
                    name: "Bench Press",
                    sets: [
                        set(weight: 135, reps: 8, rest: 90, at: ended, type: .warmup),
                        set(weight: 185, reps: 5, rest: 120, at: ended.addingTimeInterval(90), type: .working)
                    ]
                ),
                exerciseLog(
                    name: "Overhead Press",
                    sets: [set(weight: 95, reps: 8, rest: 90, at: ended, type: .working)]
                )
            ]
        )
        dataVM.appendCompletedSession(historical)

        vm.startWorkoutRepeatingFromCompleted(historical, now: today) { _ in }
        let repeatedID = try #require(vm.currentSession?.id)
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSets.count == 2)
        #expect(vm.logSet(exerciseIndex: 0, weight: 135, reps: 8, restTime: 90))
        #expect(vm.currentSession?.exerciseLogs[0].prefilledSetCursor == 1)
        #expect(vm.currentSession?.exerciseLogs[1].prefilledSets.count == 1)

        vm.finishWorkoutFromUI(showCompletionSummary: false)

        let completed = try #require(dataVM.completedSessions.first { $0.id == repeatedID })
        #expect(completed.endTime != nil)
        #expect(completed.exerciseLogs.count == 2)
        for log in completed.exerciseLogs {
            #expect(log.prefilledSets.isEmpty)
            #expect(log.prefilledSetCursor == 0)
        }
        #expect(completed.exerciseLogs[0].loggedSets.count == 1)
        #expect(completed.exerciseLogs[0].loggedSets[0].weight == 135)

        let stored = try #require(dataVM.sessionStore.loadSessions().first { $0.id == repeatedID })
        for log in stored.exerciseLogs {
            #expect(log.prefilledSets.isEmpty)
            #expect(log.prefilledSetCursor == 0)
        }
    }

    @Test func persistingCompletedRepeatedSessionStoresBareWorkoutExercise() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let ended = Date(timeIntervalSince1970: 1_701_200_000)
        let today = Date(timeIntervalSince1970: 1_701_300_000)
        let historical = completedSession(
            name: "Pull",
            ended: ended,
            logs: [exerciseLog(name: "Row", sets: [set(weight: 100, reps: 10, rest: 60, at: ended, type: .working)])]
        )
        var repeated = WorkoutSession.repeatingFromCompletedSession(historical, now: today)
        #expect(repeated.exerciseLogs[0].prefilledSets.count == 1)
        repeated.endTime = today.addingTimeInterval(1_800)

        let sd = SDWorkoutSessionV2.from(repeated)
        context.insert(sd)
        try context.save()

        let sdLog = try #require(sd.logs.first)
        let decodedExercise = try #require(versionedDecode(WorkoutExercise.self, from: sdLog.workoutExerciseData))
        #expect(decodedExercise.id == repeated.exerciseLogs[0].workoutExercise.id)

        let restored = try #require(sd.toDomain())
        #expect(restored.endTime == repeated.endTime)
        #expect(restored.exerciseLogs[0].prefilledSets.isEmpty)
        #expect(restored.exerciseLogs[0].prefilledSetCursor == 0)
        #expect(restored.exerciseLogs[0].workoutExercise.id == repeated.exerciseLogs[0].workoutExercise.id)
    }

    @Test func inProgressRepeatedSessionRoundTripsPrefillThroughSwiftData() throws {
        let ended = Date(timeIntervalSince1970: 1_701_400_000)
        let today = Date(timeIntervalSince1970: 1_701_500_000)
        let historical = completedSession(
            name: "Legs",
            ended: ended,
            logs: [
                exerciseLog(
                    name: "Squat",
                    sets: [
                        set(weight: 185, reps: 5, rest: 180, at: ended, type: .working),
                        set(weight: 205, reps: 3, rest: 180, at: ended.addingTimeInterval(180), type: .working)
                    ]
                )
            ]
        )
        var repeated = WorkoutSession.repeatingFromCompletedSession(historical, now: today)
        repeated.exerciseLogs[0].loggedSets = [repeated.exerciseLogs[0].prefilledSets[0]]
        repeated.exerciseLogs[0].advancePrefillCursorAfterLogging()
        #expect(repeated.endTime == nil)
        #expect(repeated.exerciseLogs[0].prefilledSetCursor == 1)

        let sd = SDWorkoutSessionV2.from(repeated)
        let restored = try #require(sd.toDomain())
        #expect(restored.endTime == nil)
        #expect(restored.exerciseLogs[0].prefilledSets.map(\.weight) == [185, 205])
        #expect(restored.exerciseLogs[0].prefilledSets.map(\.reps) == [5, 3])
        #expect(restored.exerciseLogs[0].prefilledSetCursor == 1)
        #expect(restored.exerciseLogs[0].loggedSets.count == 1)
        #expect(restored.exerciseLogs[0].prefilledSetForUpcomingLog()?.weight == 205)
    }

    @Test func yesterdayLookupReturnsMostRecentCompletedSession() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 18, 15, calendar: calendar)
        let older = session(name: "Morning", startHour: 8, endHour: 9, day: 17, calendar: calendar)
        let newest = session(name: "Evening", startHour: 18, endHour: 19, day: 17, calendar: calendar)
        let incomplete = session(name: "Unfinished", startHour: 20, endHour: nil, day: 17, calendar: calendar)
        let today = session(name: "Today", startHour: 7, endHour: 8, day: 18, calendar: calendar)
        let twoDaysAgo = session(name: "Older", startHour: 7, endHour: 8, day: 16, calendar: calendar)

        let found = RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(
            in: [older, incomplete, today, twoDaysAgo, newest],
            reference: reference,
            calendar: calendar
        )
        #expect(found?.workout.name == "Evening")
        #expect(found?.id == newest.id)
    }

    @Test func yesterdayLookupBreaksEndTimeTiesByLaterStart() {
        let calendar = utcCalendar()
        let end = date(2026, 12, 17, 18, calendar: calendar)
        let earlier = session(name: "Early start", start: date(2026, 12, 17, 9, calendar: calendar), end: end)
        let later = session(name: "Late start", start: date(2026, 12, 17, 12, calendar: calendar), end: end)
        let found = RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(
            in: [earlier, later],
            reference: date(2026, 12, 18, 10, calendar: calendar),
            calendar: calendar
        )
        #expect(found?.workout.name == "Late start")
    }

    @Test func yesterdayLookupReturnsNilWhenNothingCompletedYesterday() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 18, 15, calendar: calendar)
        #expect(
            RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(
                in: [],
                reference: reference,
                calendar: calendar
            ) == nil
        )

        let incomplete = session(name: "Open", startHour: 18, endHour: nil, day: 17, calendar: calendar)
        let today = session(name: "Today", startHour: 9, endHour: 10, day: 18, calendar: calendar)
        let older = session(name: "Older", startHour: 9, endHour: 10, day: 15, calendar: calendar)
        #expect(
            RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(
                in: [incomplete, today, older],
                reference: reference,
                calendar: calendar
            ) == nil
        )
    }

    // MARK: - Fixtures

    private func completedSession(
        name: String,
        ended: Date,
        notes: String = "",
        logs: [ExerciseLog],
        completedExerciseIds: [UUID] = []
    ) -> WorkoutSession {
        let workoutID = UUID()
        return WorkoutSession(
            id: UUID(),
            workout: Workout(
                id: workoutID,
                name: name,
                exercises: logs.map(\.workoutExercise)
            ),
            startTime: ended.addingTimeInterval(-3_600),
            endTime: ended,
            exerciseLogs: logs,
            completedExerciseIds: completedExerciseIds,
            sessionPlanOrigin: .workout(workoutID),
            sessionNotes: notes
        )
    }

    private func exerciseLog(
        name: String,
        exerciseId: UUID = UUID(),
        notes: String = "",
        sets: [LoggedSet]
    ) -> ExerciseLog {
        let row = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: name)),
            recommendedSets: max(1, sets.count),
            recommendedReps: "8"
        )
        return ExerciseLog(
            id: UUID(),
            workoutExercise: row,
            loggedSets: sets,
            notes: notes
        )
    }

    private func set(
        weight: Double,
        reps: Int,
        rest: Int,
        at timestamp: Date,
        type: ExerciseSetType,
        configuration: [String: String] = [:],
        dropSegments: [DropSetSegment] = [],
        rpe: Double? = nil
    ) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: rest,
            timestamp: timestamp,
            setType: type,
            configuration: configuration,
            dropSegments: dropSegments,
            rpe: rpe
        )
    }

    private func session(
        name: String,
        startHour: Int,
        endHour: Int?,
        day: Int,
        calendar: Calendar
    ) -> WorkoutSession {
        let start = date(2026, 12, day, startHour, calendar: calendar)
        let end = endHour.map { date(2026, 12, day, $0, calendar: calendar) }
        return session(name: name, start: start, end: end)
    }

    private func session(name: String, start: Date, end: Date?) -> WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Squat")),
            recommendedSets: 3,
            recommendedReps: "5"
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: [exercise]),
            startTime: start,
            endTime: end,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: [])]
        )
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: 0))!
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
