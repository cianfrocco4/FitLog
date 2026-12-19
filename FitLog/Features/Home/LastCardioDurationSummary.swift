//
//  LastCardioDurationSummary.swift
//  FitLog
//
//  Compact "last cardio duration" copy for Home and library workout rows.
//  Pure lookup and formatting so list rendering can precompute one line per workout.
//

import Foundation

enum LastCardioDurationSummary {

    /// Whole-minute phrasing for Home (`Last: 45 min`). Clock style is reserved
    /// for in-session cardio UI, not the library row.
    static func compactDuration(seconds: Int) -> String? {
        guard seconds > 0 else { return nil }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainder = seconds % 60
        if hours > 0 {
            if minutes == 0, remainder == 0 {
                return "\(hours) hr"
            }
            if remainder == 0 {
                return "\(hours) hr \(minutes) min"
            }
            return CardioMetricsCalculator.formatDuration(seconds: seconds)
        }
        if minutes > 0, remainder == 0 {
            return "\(minutes) min"
        }
        if minutes > 0 {
            return "\(minutes) min \(remainder) sec"
        }
        return "\(remainder) sec"
    }

    /// Examples: `Last: 45 min`, `Last: 1 hr 15 min`. Nil when duration is not positive.
    static func summaryLine(seconds: Int) -> String? {
        guard let duration = compactDuration(seconds: seconds) else { return nil }
        return "Last: \(duration)"
    }

    /// VoiceOver line for the same duration (e.g. `Last duration 45 minutes`).
    static func accessibilityLabel(seconds: Int) -> String? {
        guard seconds > 0 else { return nil }
        return "Last duration \(CardioMetricsCalculator.spokenDuration(seconds: seconds))"
    }

    /// Last completed cardio duration for a library workout.
    /// Nil when the workout is strength-only or no matching session has cardio time.
    static func summaryLine(
        for workout: Workout,
        sessions: [WorkoutSession],
        library: [Exercise]
    ) -> String? {
        guard let seconds = durationSeconds(for: workout, sessions: sessions, library: library) else {
            return nil
        }
        return summaryLine(seconds: seconds)
    }

    static func accessibilityLabel(
        for workout: Workout,
        sessions: [WorkoutSession],
        library: [Exercise]
    ) -> String? {
        guard let seconds = durationSeconds(for: workout, sessions: sessions, library: library) else {
            return nil
        }
        return accessibilityLabel(seconds: seconds)
    }

    /// Precomputed lines keyed by library workout id. Workouts with no line are absent.
    static func summaryLinesByWorkoutID(
        workouts: [Workout],
        sessions: [WorkoutSession],
        library: [Exercise]
    ) -> [UUID: String] {
        var lines: [UUID: String] = [:]
        lines.reserveCapacity(workouts.count)
        for workout in workouts {
            if let line = summaryLine(for: workout, sessions: sessions, library: library) {
                lines[workout.id] = line
            }
        }
        return lines
    }

    static func accessibilityLabelsByWorkoutID(
        workouts: [Workout],
        sessions: [WorkoutSession],
        library: [Exercise]
    ) -> [UUID: String] {
        var labels: [UUID: String] = [:]
        labels.reserveCapacity(workouts.count)
        for workout in workouts {
            if let label = accessibilityLabel(for: workout, sessions: sessions, library: library) {
                labels[workout.id] = label
            }
        }
        return labels
    }

    private static func durationSeconds(
        for workout: Workout,
        sessions: [WorkoutSession],
        library: [Exercise]
    ) -> Int? {
        guard workout.workoutKind == .cardio || workout.workoutKind == .hybrid else { return nil }
        let matching = sessions.filter { session in
            session.isCompleted && matches(session, libraryWorkoutID: workout.id)
        }
        guard let session = matching.max(by: {
            ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime)
        }) else { return nil }
        let seconds = CardioSessionAggregatesCalculator.aggregates(
            for: session,
            exercises: library
        ).durationSeconds
        return seconds > 0 ? seconds : nil
    }

    private static func matches(_ session: WorkoutSession, libraryWorkoutID: UUID) -> Bool {
        if session.sessionPlanOrigin?.libraryWorkoutId == libraryWorkoutID { return true }
        if session.sessionPlanOrigin == nil, session.workout.id == libraryWorkoutID { return true }
        return false
    }
}
