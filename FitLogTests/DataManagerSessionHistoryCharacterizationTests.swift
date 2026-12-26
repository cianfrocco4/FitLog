//
//  DataManagerSessionHistoryCharacterizationTests.swift
//  FitLogTests
//
//  Pins completed-session history helpers before they move out of DataManager.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct DataManagerSessionHistoryCharacterizationTests {

    @Test func appendCompletedSession_clearsRepeatPrefillWhenSessionEnded() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let exercise = dm.globalExercises[0]
        let row = WorkoutExercise(id: UUID(), exercise: exercise)
        var session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Prefill Day", exercises: [row]),
            startTime: Date(timeIntervalSince1970: 1_800_003_000),
            endTime: Date(timeIntervalSince1970: 1_800_003_600),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: row,
                    loggedSets: [],
                    prefilledSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(timeIntervalSince1970: 1_800_003_100),
                            setType: .working
                        )
                    ],
                    prefilledSetCursor: 0
                )
            ]
        )
        #expect(!session.exerciseLogs[0].prefilledSets.isEmpty)

        dm.appendCompletedSession(session)
        session = dm.completedSessions.first(where: { $0.id == session.id })!
        #expect(session.exerciseLogs[0].prefilledSets.isEmpty)
    }

    @Test func restoreCompletedSession_sortsByEndTimeDescending() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workout = Workout(id: UUID(), name: "Sort Day", exercises: [])
        let older = DataManagerTestSupport.completedSession(
            workout: workout,
            startTime: Date(timeIntervalSince1970: 1_800_003_000)
        )
        let newer = DataManagerTestSupport.completedSession(
            workout: workout,
            startTime: Date(timeIntervalSince1970: 1_800_004_000)
        )
        dm.appendCompletedSession(older)
        dm.appendCompletedSession(newer)
        #expect(dm.deleteCompletedSession(id: newer.id))

        #expect(dm.restoreCompletedSession(newer))
        #expect(dm.completedSessions.map(\.id) == [newer.id, older.id])
    }

    @Test func mostRecentCompletedSessionToday_matchesPlanOriginAndLegacyWorkoutId() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let libraryId = dm.createWorkout(name: "Today Push")
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

        var originMatch = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "Renamed", exercises: []),
            startTime: today
        )
        originMatch.sessionPlanOrigin = .workout(libraryId)

        var legacyMatch = DataManagerTestSupport.completedSession(
            workout: Workout(id: libraryId, name: "Today Push", exercises: []),
            startTime: today.addingTimeInterval(3600)
        )
        legacyMatch.sessionPlanOrigin = nil

        var otherDay = DataManagerTestSupport.completedSession(
            workout: Workout(id: libraryId, name: "Today Push", exercises: []),
            startTime: yesterday
        )
        otherDay.sessionPlanOrigin = .workout(libraryId)

        dm.appendCompletedSession(originMatch)
        dm.appendCompletedSession(legacyMatch)
        dm.appendCompletedSession(otherDay)

        let found = dm.mostRecentCompletedSessionToday(
            forLibraryWorkoutId: libraryId,
            referenceDate: today,
            calendar: calendar
        )
        #expect(found?.id == legacyMatch.id)
    }

    @Test func workoutForNewSession_usesLibraryWhenPresent() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let libraryId = dm.createWorkout(name: "Library Push")
        dm.renameWorkout(dm.workout(id: libraryId)!, newName: "Library Push Renamed")

        let historical = DataManagerTestSupport.completedSession(
            workout: Workout(id: libraryId, name: "Library Push", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_005_000)
        )
        let resolved = dm.workoutForNewSession(fromCompleted: historical)
        #expect(resolved.id == libraryId)
        #expect(resolved.name == "Library Push Renamed")

        let orphan = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "Deleted Template", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_005_100)
        )
        let fallback = dm.workoutForNewSession(fromCompleted: orphan)
        #expect(fallback.name == "Deleted Template")
    }

    @Test func saveSessions_persistsInMemoryHistory() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let session = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "Manual Save", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_006_000)
        )
        dm.completedSessions = [session]
        #expect(dm.saveSessions())

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.completedSessions.map(\.id) == [session.id])
    }

    @Test func refreshCompletedSessions_reloadsFromStore() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let session = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "Refresh", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_007_000)
        )
        dm.appendCompletedSession(session)
        dm.completedSessions = []
        dm.refreshCompletedSessions()
        #expect(dm.completedSessions.map(\.id) == [session.id])
    }
}
