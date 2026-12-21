//
//  HistoryRepeatYesterdaySummary.swift
//  FitLog
//
//  Copy and lookup for repeating yesterday’s completed session from History.
//  Does not start a workout on its own — callers present an explicit CTA.
//

import Foundation

enum HistoryRepeatYesterdaySummary {
    static let caption = "Yesterday"
    static let buttonTitle = "Repeat yesterday"
    static let accessibilityHint =
        "Starts a new workout today from yesterday’s session. Yesterday’s log stays unchanged."

    /// Completed session to offer as Repeat yesterday. Nil when yesterday has no completed session.
    static func matchingSession(
        in sessions: [WorkoutSession],
        reference: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutSession? {
        RepeatWorkoutLookup.mostRecentCompletedSessionYesterday(
            in: sessions,
            reference: reference,
            calendar: calendar
        )
    }

    /// True when this completed session ended on the calendar day before `reference`.
    static func isYesterday(
        _ session: WorkoutSession,
        reference: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        guard session.isCompleted, let end = session.endTime else { return false }
        let startOfToday = calendar.startOfDay(for: reference)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) else {
            return false
        }
        return calendar.isDate(end, inSameDayAs: yesterday)
    }

    static func repeatActionTitle(
        for session: WorkoutSession,
        reference: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        isYesterday(session, reference: reference, calendar: calendar)
            ? buttonTitle
            : "Repeat workout"
    }

    /// Compact line under the workout name: exercise/set counts and clock time.
    static func detailLine(for session: WorkoutSession) -> String {
        let exercises = session.exerciseLogs.count
        let sets = session.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
        let when = (session.endTime ?? session.startTime).formatted(date: .omitted, time: .shortened)
        if exercises == 0 {
            return "No exercises logged · \(when)"
        }
        let exerciseWord = exercises == 1 ? "exercise" : "exercises"
        let setWord = sets == 1 ? "set" : "sets"
        return "\(exercises) \(exerciseWord) · \(sets) \(setWord) · \(when)"
    }
}
