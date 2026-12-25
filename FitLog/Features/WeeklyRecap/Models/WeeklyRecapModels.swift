//
//  WeeklyRecapModels.swift
//  FitLog
//
//  Primitive weekly recap snapshot. Generation stays on-device and unit-testable.
//

import Foundation

struct WeeklyRecapMuscleShare: Equatable, Sendable, Identifiable {
    var name: String
    var volumeLbRep: Double

    var id: String { name }
}

struct WeeklyRecap: Equatable, Sendable {
    var weekKey: String
    var weekStart: Date
    var weekEndExclusive: Date
    var sessionsCompleted: Int
    /// Nil when Plan history is missing or incomplete. Never invent a schedule.
    var sessionsPlanned: Int?
    var volumeLbRep: Double
    var volumePriorWeekLbRep: Double
    var volumeDeltaFraction: Double?
    var prCount: Int
    var prHighlight: String?
    var topMuscles: [WeeklyRecapMuscleShare]
    var dayStreak: Int
    var consistencyLockActive: Bool
    var consistencyLockReasonTitle: String?
    var isEmptyWeek: Bool
    var headline: String
    var sessionsLine: String
    var volumeLine: String
    var prLine: String
    var musclesLine: String
    var streakLine: String
    var consistencyLine: String?

    var citesPlannedSessions: Bool { sessionsPlanned != nil }

    var accessibilitySummary: String {
        var parts = [headline]
        let range = weekRangeLine()
        if !range.isEmpty {
            parts.append(range)
        }
        parts.append(contentsOf: [sessionsLine, volumeLine, prLine, musclesLine, streakLine])
        if let consistencyLine {
            parts.append(consistencyLine)
        }
        return parts.joined(separator: " ")
    }

    func weekRangeLine(calendar: Calendar = .current) -> String {
        WeeklyRecapWeekCaption.rangeLine(
            weekStart: weekStart,
            weekEndExclusive: weekEndExclusive,
            calendar: calendar
        )
    }

    func listDetailLine(calendar: Calendar = .current) -> String {
        WeeklyRecapWeekCaption.detailLine(recap: self, calendar: calendar)
    }
}

enum WeeklyRecapWeekCaption {
    /// Inclusive local date range for an ISO week, e.g. `Dec 21–27`.
    static func rangeLine(
        weekStart: Date,
        weekEndExclusive: Date,
        calendar: Calendar = .current
    ) -> String {
        let iso = WeeklyRecapAvailability.isoCalendar(from: calendar)
        let startDay = iso.startOfDay(for: weekStart)
        let lastDay: Date
        if weekEndExclusive > weekStart,
           let previous = iso.date(byAdding: .second, value: -1, to: weekEndExclusive) {
            lastDay = iso.startOfDay(for: previous)
        } else {
            lastDay = startDay
        }

        let formatter = DateFormatter()
        formatter.calendar = iso
        formatter.timeZone = iso.timeZone
        formatter.locale = calendar.locale ?? Locale.autoupdatingCurrent

        if iso.isDate(startDay, inSameDayAs: lastDay) {
            formatter.setLocalizedDateFormatFromTemplate("MMM d")
            return formatter.string(from: startDay)
        }

        let sameMonth = iso.component(.month, from: startDay) == iso.component(.month, from: lastDay)
            && iso.component(.year, from: startDay) == iso.component(.year, from: lastDay)
        if sameMonth {
            formatter.setLocalizedDateFormatFromTemplate("MMM d")
            let start = formatter.string(from: startDay)
            formatter.setLocalizedDateFormatFromTemplate("d")
            let end = formatter.string(from: lastDay)
            return "\(start)–\(end)"
        }

        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return "\(formatter.string(from: startDay))–\(formatter.string(from: lastDay))"
    }

    static func detailLine(
        recap: WeeklyRecap,
        calendar: Calendar = .current
    ) -> String {
        let range = recap.weekRangeLine(calendar: calendar)
        if range.isEmpty {
            return recap.sessionsLine
        }
        return "\(range) · \(recap.sessionsLine)"
    }
}

struct WeeklyRecapInput: Sendable {
    var now: Date
    var calendar: Calendar
    var weekContaining: Date
    var completedSessions: [WorkoutSession]
    var historySessions: [WorkoutSession]
    var plannedSessions: Int?
    var plannedHistoryComplete: Bool
    var musclesByExerciseID: [UUID: [String]]
    var dayStreak: Int
    var consistencyLockWindows: [ConsistencyLockWindow]
    var weightUnit: WeightDisplayUnit
}
