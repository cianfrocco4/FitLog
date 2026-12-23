//
//  HistoryModels.swift
//  FitLog
//

import Foundation

// MARK: - Time range & main tab

enum HistoryDayRange: Hashable, Identifiable, CaseIterable, Sendable {
    case d30, m3, y1, all

    var id: Self { self }

    static let defaultRange: HistoryDayRange = .d30

    /// Analytics date ranges available on the free tier (Overview / Explore).
    /// The Sessions list is not limited to these ranges.
    static let freeTierCases: [HistoryDayRange] = [.d30]

    /// Default range for free-tier users on first launch.
    static let freeTierDefault: HistoryDayRange = .d30

    var requiresPremium: Bool {
        !Self.freeTierCases.contains(self)
    }

    /// Returns a range allowed for the user's subscription tier.
    static func effectiveRange(selected: HistoryDayRange, isPremium: Bool) -> HistoryDayRange {
        guard !isPremium, selected.requiresPremium else { return selected }
        return freeTierDefault
    }

    /// Whether applying `selected` is allowed for the current subscription tier (no mutation).
    static func allowsSelection(_ selected: HistoryDayRange, isPremium: Bool) -> Bool {
        PremiumGatedSelection.shouldApply(requiresPremium: selected.requiresPremium, hasPremiumAccess: isPremium)
    }

    /// Robinhood-style Overview pill label.
    var pillLabel: String {
        switch self {
        case .d30: return "30D"
        case .m3: return "3M"
        case .y1: return "1Y"
        case .all: return "All"
        }
    }

    var menuLabel: String {
        switch self {
        case .d30: return "Last 30 days"
        case .m3: return "Last 3 months"
        case .y1: return "Last year"
        case .all: return "All time"
        }
    }

    var rangeDescription: String {
        switch self {
        case .d30: return "last 30 days"
        case .m3: return "last 3 months"
        case .y1: return "last year"
        case .all: return "all time"
        }
    }

    var emptySessionsMessage: String {
        switch self {
        case .all: return "No workouts completed yet"
        default: return "No workouts completed in the \(rangeDescription)"
        }
    }

    /// Trailing window length in days. `nil` means all recorded history.
    var trailingDayCount: Double? {
        switch self {
        case .d30: return 30
        case .m3: return 90
        case .y1: return 365
        case .all: return nil
        }
    }

    func cutoff(from now: Date = Date(), calendar: Calendar = .current) -> Date {
        _ = calendar
        guard let days = trailingDayCount else { return .distantPast }
        return now.addingTimeInterval(-days * 86400)
    }

    /// Window immediately before the current range, same length (for compare).
    /// All-time has no prior window of equal length.
    func priorWindow(from now: Date = Date(), calendar: Calendar = .current) -> (start: Date, end: Date)? {
        _ = calendar
        guard let days = trailingDayCount else { return nil }
        let currentStart = now.addingTimeInterval(-days * 86400)
        let priorStart = now.addingTimeInterval(-2 * days * 86400)
        return (priorStart, currentStart)
    }

    /// Whole-week shift to align prior-period week buckets onto the current chart x-axis.
    func priorToCurrentWeekShift(from now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let (priorStart, _) = priorWindow(from: now, calendar: calendar) else { return nil }
        let currentStart = cutoff(from: now, calendar: calendar)
        let priorWeekStart = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: priorStart)
        ) ?? priorStart
        let currentWeekStart = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: currentStart)
        ) ?? currentStart
        return calendar.dateComponents([.weekOfYear], from: priorWeekStart, to: currentWeekStart).weekOfYear
    }
}

enum HistoryMainTab: String, CaseIterable, Identifiable {
    case overview, sessions, explore

    var id: String { rawValue }

    var label: String {
        switch self {
        case .overview: return "Overview"
        case .sessions: return "Sessions"
        case .explore: return "Explore"
        }
    }
}

struct HistoryKPIs: Equatable {
    let sessions: Int
    let totalSets: Int
    let totalVolume: Double
    let avgSessionSeconds: Int
    let daysTrained: Int

    static let empty = HistoryKPIs(
        sessions: 0,
        totalSets: 0,
        totalVolume: 0,
        avgSessionSeconds: 0,
        daysTrained: 0
    )
}

struct HistorySessionSummary: Equatable {
    let setCount: Int
    let volume: Double
    let durationSeconds: Int
    let prKinds: [PersonalRecordEvent.Kind]
}

struct YearHeatmapDay: Identifiable {
    let id: Date
    let date: Date
    let sessionCount: Int
}

struct MuscleVolumeRow: Identifiable {
    let name: String
    let volume: Double
    var id: String { name }
}

struct WeekData: Identifiable {
    let id: Date
    let weekStart: Date
    let count: Int
}

struct WeekVolumeData: Identifiable {
    let id: Date
    let weekStart: Date
    let volume: Double
}

struct WeekCardioData: Identifiable {
    let id: Date
    let weekStart: Date
    let minutes: Double
    let distanceKm: Double
}

struct WorkoutDurationPoint: Identifiable {
    let id: UUID
    let date: Date
    let minutes: Int
}

struct ExerciseProgressionPoint: Identifiable {
    let id: UUID
    let date: Date
    let estOneRM: Double
}

struct ExerciseVolumePoint: Identifiable {
    let id: UUID
    let date: Date
    let volumeLbRep: Double
}

struct MuscleSessionVolumePoint: Identifiable {
    let id: UUID
    let date: Date
    let volume: Double
}

enum ExerciseHistoryDataScope: String, CaseIterable {
    case selectedRange
    case allTime

    var label: String {
        switch self {
        case .selectedRange: return "Selected range"
        case .allTime: return "All time"
        }
    }

    var requiresPremium: Bool { self == .allTime }

    /// Whether applying `selected` is allowed for the current subscription tier (no mutation).
    static func allowsSelection(_ selected: ExerciseHistoryDataScope, isPremium: Bool) -> Bool {
        PremiumGatedSelection.shouldApply(requiresPremium: selected.requiresPremium, hasPremiumAccess: isPremium)
    }
}

struct ExerciseStat: Identifiable {
    let id: UUID
    let sampleExercise: Exercise
    let sessions: Int
    let totalSets: Int
    let volume: Double
}

struct MuscleGroupStat {
    let name: String
    let sessions: Int
    let exerciseCount: Int
}

struct HistorySessionSection: Identifiable {
    let id: String
    let title: String
    let sessions: [WorkoutSession]
}
