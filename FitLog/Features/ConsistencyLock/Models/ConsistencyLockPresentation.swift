//
//  ConsistencyLockPresentation.swift
//  FitLog
//
//  Copy and Home/More status strings for Consistency Lock.
//

import Foundation

enum ConsistencyLockCopy {
    static let moreRowTitle = "Consistency Lock"
    static let featureTitle = "Consistency Lock"
    static let moreRowHint = "Opens streak-preserving pause settings"
    static let homeHint = "Opens Consistency Lock to manage or resume"
    static let emptyHistory = "No pause history yet."
    static let inactiveFooter = "Pause training without breaking your streak. Paused days freeze the count and never add fake workout days."
    static let activate = "Start Consistency Lock"
    static let resume = "Resume training"
    static let reasonLabel = "Reason"
    static let plannedEndLabel = "Planned end date"
    static let noteLabel = "Note"
    static let historyTitle = "Pause history"
    static let deleteHistory = "Delete"
    static let noEndDate = "No end date"
    static let activeStatus = "Active"

    static func homeHeadline(reason: ConsistencyLockReason) -> String {
        "Consistency Lock · \(reason.displayTitle)"
    }

    static func homeDetail(plannedEndDate: Date?, calendar: Calendar = .current) -> String {
        guard let plannedEndDate else { return "Paused · streak frozen" }
        return "Until \(formattedDay(plannedEndDate, calendar: calendar)) · streak frozen"
    }

    static func historySubtitle(window: ConsistencyLockWindow, calendar: Calendar = .current) -> String {
        let start = formattedDay(
            ConsistencyLockCalendar.resolvedStart(of: window, calendar: calendar),
            calendar: calendar
        )
        if window.endedAt != nil {
            return "\(start) – \(formattedDay(historyDisplayEnd(window: window, calendar: calendar), calendar: calendar))"
        }
        if let planned = ConsistencyLockCalendar.resolvedPlannedEnd(of: window, calendar: calendar) {
            return "\(start) – \(formattedDay(planned, calendar: calendar))"
        }
        return "\(start) – open"
    }

    /// Auto-expired pauses store `endedAt` as the day after the planned end so
    /// coverage stays inclusive. History should still show the planned end date.
    /// Manual early resumes keep the actual resume day.
    static func historyDisplayEnd(window: ConsistencyLockWindow, calendar: Calendar = .current) -> Date {
        let ended = ConsistencyLockCalendar.resolvedEndedDay(of: window, calendar: calendar)
            ?? calendar.startOfDay(for: window.endedAt ?? window.startDate)
        guard let planned = ConsistencyLockCalendar.resolvedPlannedEnd(of: window, calendar: calendar),
              let dayAfterPlanned = calendar.date(byAdding: .day, value: 1, to: planned),
              calendar.isDate(ended, inSameDayAs: dayAfterPlanned)
        else {
            return ended
        }
        return planned
    }

    static func formattedDay(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

enum ConsistencyLockPresentation {
    static func moreRowValue(active: ConsistencyLockWindow?) -> String? {
        guard let active else { return nil }
        return active.reason.displayTitle
    }

    static func homeAccessibilityLabel(
        window: ConsistencyLockWindow,
        calendar: Calendar = .current
    ) -> String {
        let detail = ConsistencyLockCopy.homeDetail(
            plannedEndDate: window.plannedEndDate,
            calendar: calendar
        )
        return "\(ConsistencyLockCopy.homeHeadline(reason: window.reason)). \(detail)"
    }
}
