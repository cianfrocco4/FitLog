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

    static func monthDrawerTitle(isExpanded: Bool) -> String {
        isExpanded ? hideMonth : showMonth
    }

    static func statusLabel(_ status: PlanScheduleDayStatus) -> String {
        switch status {
        case .logged: return "Logged workout"
        case .missedWorkout: return "Missed planned workout"
        case .rest: return "Rest"
        case .unscheduled: return "Unscheduled"
        case .plannedWorkout: return "Workout planned"
        }
    }

    static func accessibilityLabel(
        date: Date,
        isToday: Bool,
        title: String,
        status: PlanScheduleDayStatus
    ) -> String {
        let when = date.formatted(date: .abbreviated, time: .omitted)
        let prefix = isToday ? "Today, " : ""
        return "\(prefix)\(when). \(title). \(statusLabel(status))."
    }

    static func moveActionName(weekdayLabel: String, dayNumber: String) -> String {
        "Move to \(weekdayLabel) \(dayNumber)"
    }
}
