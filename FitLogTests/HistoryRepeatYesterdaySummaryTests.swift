//
//  HistoryRepeatYesterdaySummaryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct HistoryRepeatYesterdaySummaryTests {

    @Test func matchingSessionUsesYesterdayLookup() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 20, 15, calendar: calendar)
        let morning = session(name: "Morning", startHour: 8, endHour: 9, day: 19, calendar: calendar)
        let evening = session(name: "Evening", startHour: 18, endHour: 19, day: 19, calendar: calendar)
        let today = session(name: "Today", startHour: 7, endHour: 8, day: 20, calendar: calendar)
        let incomplete = session(name: "Open", startHour: 20, endHour: nil, day: 19, calendar: calendar)

        let found = HistoryRepeatYesterdaySummary.matchingSession(
            in: [morning, incomplete, today, evening],
            reference: reference,
            calendar: calendar
        )
        #expect(found?.workout.name == "Evening")
        #expect(found?.id == evening.id)
    }

    @Test func matchingSessionIsNilWhenYesterdayHasNoCompletedSession() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 20, 15, calendar: calendar)
        let today = session(name: "Today", startHour: 9, endHour: 10, day: 20, calendar: calendar)
        let older = session(name: "Older", startHour: 9, endHour: 10, day: 18, calendar: calendar)
        let open = session(name: "Open", startHour: 18, endHour: nil, day: 19, calendar: calendar)
        #expect(
            HistoryRepeatYesterdaySummary.matchingSession(
                in: [today, older, open],
                reference: reference,
                calendar: calendar
            ) == nil
        )
        #expect(
            HistoryRepeatYesterdaySummary.matchingSession(
                in: [],
                reference: reference,
                calendar: calendar
            ) == nil
        )
    }

    @Test func isYesterdayOnlyForCompletedSessionsOnThePriorDay() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 20, 12, calendar: calendar)
        let yesterday = session(name: "Push A", startHour: 18, endHour: 19, day: 19, calendar: calendar)
        let today = session(name: "Today", startHour: 8, endHour: 9, day: 20, calendar: calendar)
        let twoDaysAgo = session(name: "Older", startHour: 8, endHour: 9, day: 18, calendar: calendar)
        let unfinished = session(name: "Open", startHour: 18, endHour: nil, day: 19, calendar: calendar)

        #expect(HistoryRepeatYesterdaySummary.isYesterday(yesterday, reference: reference, calendar: calendar))
        #expect(!HistoryRepeatYesterdaySummary.isYesterday(today, reference: reference, calendar: calendar))
        #expect(!HistoryRepeatYesterdaySummary.isYesterday(twoDaysAgo, reference: reference, calendar: calendar))
        #expect(!HistoryRepeatYesterdaySummary.isYesterday(unfinished, reference: reference, calendar: calendar))
    }

    @Test func repeatActionTitleUsesYesterdayCopyOnlyForYesterday() {
        let calendar = utcCalendar()
        let reference = date(2026, 12, 20, 12, calendar: calendar)
        let yesterday = session(name: "Push A", startHour: 18, endHour: 19, day: 19, calendar: calendar)
        let older = session(name: "Pull A", startHour: 18, endHour: 19, day: 17, calendar: calendar)
        #expect(
            HistoryRepeatYesterdaySummary.repeatActionTitle(
                for: yesterday,
                reference: reference,
                calendar: calendar
            ) == "Repeat yesterday"
        )
        #expect(
            HistoryRepeatYesterdaySummary.repeatActionTitle(
                for: older,
                reference: reference,
                calendar: calendar
            ) == "Repeat workout"
        )
    }

    @Test func detailLineCountsExercisesAndSets() {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let working = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: Date(),
            setType: .working
        )
        let ended = Date(timeIntervalSince1970: 1_766_232_000)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [exercise]),
            startTime: ended.addingTimeInterval(-3_600),
            endTime: ended,
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: [working, working, working])
            ]
        )
        let line = HistoryRepeatYesterdaySummary.detailLine(for: session)
        #expect(line.hasPrefix("1 exercise · 3 sets · "))
        #expect(!line.contains("No exercises"))
    }

    @Test func detailLineHandlesEmptyLogs() {
        let ended = Date(timeIntervalSince1970: 1_766_232_000)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Empty", exercises: []),
            startTime: ended.addingTimeInterval(-1_800),
            endTime: ended,
            exerciseLogs: []
        )
        let line = HistoryRepeatYesterdaySummary.detailLine(for: session)
        #expect(line.hasPrefix("No exercises logged · "))
    }

    // MARK: - Fixtures

    private func session(
        name: String,
        startHour: Int,
        endHour: Int?,
        day: Int,
        calendar: Calendar
    ) -> WorkoutSession {
        let start = date(2026, 12, day, startHour, calendar: calendar)
        let end = endHour.map { date(2026, 12, day, $0, calendar: calendar) }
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
}
