//
//  PlanSchedulePresentation.swift
//  FitLog
//
//  Week-first schedule rows and month-drawer copy for the Plan tab.
//

import Foundation

enum PlanScheduleDayStatus: String, Equatable, Sendable {
    case logged
    case missedWorkout
    case rest
    case unscheduled
    case plannedWorkout
}

enum PlanScheduleStatusEmphasis: String, Equatable, Sendable {
    case success
    case caution
    case accent
    case secondary
}

struct PlanScheduleDayPresentation: Equatable, Identifiable, Sendable {
    var id: String { dayKey }
    var date: Date
    var dayKey: String
    var weekdayLabel: String
    var dayNumber: String
    var title: String
    var status: PlanScheduleDayStatus
    var statusLabel: String
    var isToday: Bool
    var isPast: Bool
    var canDrag: Bool
    var canDrop: Bool
    var accessibilityLabel: String
    var accessibilityHint: String
}

enum PlanSchedulePresentation {
    static let weekTitle = "This week"
    static let previousWeek = "Previous week"
    static let nextWeek = "Next week"
    static let showMonth = "Show month"
    static let hideMonth = "Hide month"
    static let monthDrawerHint = "Expands or collapses the month calendar"
    static let dragHint = "Drag this workout onto another day to reschedule"
    static let dropHint = "Drop a planned workout here to reschedule"
    static let moveAction = "Move to another day"
    static let moveSheetTitle = "Move workout"
    static let cannotMovePast = "Past days stay as logged"
    static let startWorkout = "Start workout"
    static let startAnotherWorkout = "Start another workout"
    static let completedSection = "Completed"
    static let loggedTodaySection = "Logged today"

    static func monthDrawerTitle(isExpanded: Bool) -> String {
        isExpanded ? hideMonth : showMonth
    }

    static func statusLabel(_ status: PlanScheduleDayStatus, isToday: Bool = false) -> String {
        switch status {
        case .logged: return isToday ? "Done today" : "Logged"
        case .missedWorkout: return "Missed planned workout"
        case .rest: return "Rest"
        case .unscheduled: return "Unscheduled"
        case .plannedWorkout: return "Workout planned"
        }
    }

    static func statusSystemImage(_ status: PlanScheduleDayStatus) -> String {
        switch status {
        case .logged: return "checkmark.circle.fill"
        case .missedWorkout: return "exclamationmark.circle.fill"
        case .rest: return "moon.zzz.fill"
        case .unscheduled: return "minus"
        case .plannedWorkout: return "dumbbell.fill"
        }
    }

    static func statusEmphasis(_ status: PlanScheduleDayStatus) -> PlanScheduleStatusEmphasis {
        switch status {
        case .logged: return .success
        case .missedWorkout: return .caution
        case .plannedWorkout: return .accent
        case .rest, .unscheduled: return .secondary
        }
    }

    static func startActionTitle(alreadyLogged: Bool) -> String {
        alreadyLogged ? startAnotherWorkout : startWorkout
    }

    static func completedSectionTitle(isToday: Bool) -> String {
        isToday ? loggedTodaySection : completedSection
    }

    /// Logged days stay full opacity so the week's checkmarks read as done.
    static func rowOpacity(isPast: Bool, status: PlanScheduleDayStatus) -> Double {
        (isPast && status != .logged) ? 0.72 : 1
    }

    static func accessibilityLabel(
        date: Date,
        isToday: Bool,
        title: String,
        status: PlanScheduleDayStatus
    ) -> String {
        let when = date.formatted(date: .abbreviated, time: .omitted)
        let prefix = isToday ? "Today, " : ""
        return "\(prefix)\(when). \(title). \(statusLabel(status, isToday: isToday))."
    }

    static func moveActionName(weekdayLabel: String, dayNumber: String) -> String {
        "Move to \(weekdayLabel) \(dayNumber)"
    }
}
