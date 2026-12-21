//
//  PlanCalendarPresentation.swift
//  FitLog
//
//  User-facing Plan copy: calendar tips and rotation-start language.
//

import Foundation

enum PlanCalendarPresentation {
    static let programActionTitle = "Program"
    static let programActionHint = "Opens your weekly schedule, program builder, and active program"

    static let calendarTipTitle = "Using the calendar"
    static let calendarTipAccessibilityLabel = "Calendar tips"
    static let calendarTipAccessibilityHint = "Shows how to change months, refresh, and edit days"

    static let calendarTipParagraphs: [String] = [
        "Swipe left or right on the calendar to change months.",
        "Pull down to refresh plan data.",
        "Tap a day to swap the workout or mark rest.",
        "Long-press a day, or use the context menu, to edit the whole week.",
        "Missed planned workouts advance the rotation so upcoming days stay in sync."
    ]

    static var calendarTipBody: String {
        calendarTipParagraphs.joined(separator: " ")
    }

    static let rotationStartHeader = "Rotation start"
    static let cycleStartDayTitle = "Cycle start day"
    static let rotationStartExplanation =
        "Makes this day the cycle start day. Upcoming default workouts continue from this template. Day swaps already apply; use this after you reshuffle the week and want the split to line up again."
    static let rotationStartButton = "Set as cycle start day"

    static func containsRotationAnchorJargon(_ text: String) -> Bool {
        text.range(of: "rotation anchor", options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}
