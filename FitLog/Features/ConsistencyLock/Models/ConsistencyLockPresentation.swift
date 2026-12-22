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
        let start = formattedDay(window.startDate, calendar: calendar)
        if let endedAt = window.endedAt {
            return "\(start) – \(formattedDay(endedAt, calendar: calendar))"
        }
        if let planned = window.plannedEndDate {
            return "\(start) – \(formattedDay(planned, calendar: calendar))"
        }
        return "\(start) – open"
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
