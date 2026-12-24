//
//  PlanTabSegment.swift
//  FitLog
//
//  Plan tab answers two questions: what's on this week, and what's my program.
//

import Foundation

enum PlanTabSegment: String, CaseIterable, Identifiable, Equatable, Sendable {
    case schedule
    case programsAndRoutines

    var id: String { rawValue }

    var title: String {
        switch self {
        case .schedule:
            return "Schedule"
        case .programsAndRoutines:
            return "Programs & Routines"
        }
    }

    var accessibilityHint: String {
        switch self {
        case .schedule:
            return "Shows this week's planned workouts"
        case .programsAndRoutines:
            return "Shows your program, splits, and workout templates"
        }
    }
}

/// Local Plan chrome: selected segment and whether the month drawer is open.
struct PlanTabSegmentState: Equatable, Sendable {
    var segment: PlanTabSegment
    var isMonthDrawerExpanded: Bool

    static let initial = PlanTabSegmentState(
        segment: .schedule,
        isMonthDrawerExpanded: false
    )

    var showsSchedule: Bool { segment == .schedule }
    var showsProgramsAndRoutines: Bool { segment == .programsAndRoutines }
    var showsMonthGrid: Bool { showsSchedule && isMonthDrawerExpanded }

    mutating func select(_ segment: PlanTabSegment) {
        self.segment = segment
    }

    mutating func toggleMonthDrawer() {
        isMonthDrawerExpanded.toggle()
    }

    mutating func setMonthDrawerExpanded(_ expanded: Bool) {
        isMonthDrawerExpanded = expanded
    }

    mutating func collapseMonthDrawer() {
        isMonthDrawerExpanded = false
    }
}
