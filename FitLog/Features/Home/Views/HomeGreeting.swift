//
//  HomeGreeting.swift
//  FitLog
//
//  Personalized Home copy: first name, navigation title, and today subtitle.
//

import Foundation

enum HomeGreeting {
    static func firstName(from fullName: String) -> String? {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
    }

    /// Date-line subtitle for the Home Today card.
    /// When nothing is scheduled, this is the single "nothing scheduled" line so the
    /// card body can show either catch-up guidance or the empty-state heading without repeating it.
    static func contextualSubtitle(
        plan: ResolvedScheduleDay,
        weekGlance: WorkoutAnalyticsCalculator.WeekAtAGlance?,
        scheduledWorkoutName: String?,
        hasCatchUpMakeup: Bool = false
    ) -> String {
        switch plan {
        case .rest:
            if let glance = weekGlance, glance.completedCount > 0 {
                return "Rest day — you've logged \(glance.completedCount) workout\(glance.completedCount == 1 ? "" : "s") this week."
            }
            return "Rest day — recovery is part of the program."
        case .unscheduled:
            return unscheduledSubtitle(weekGlance: weekGlance, hasCatchUpMakeup: hasCatchUpMakeup)
        case .workout:
            if let name = scheduledWorkoutName, !name.isEmpty {
                return "\(name) is on the schedule today."
            }
            return "You have a workout planned for today."
        }
    }

    /// Extra "Nothing scheduled" heading under the date. Hidden when a catch-up
    /// workout is already the focus of the card, and whenever the subtitle already
    /// carries that empty-state message.
    static func showsUnscheduledEmptyHeading(
        plan: ResolvedScheduleDay,
        hasCatchUpMakeup: Bool
    ) -> Bool {
        guard case .unscheduled = plan else { return false }
        return !hasCatchUpMakeup
    }

    static func unscheduledEmptyHeading() -> String {
        "Nothing scheduled"
    }

    static func unscheduledEmptyDetail() -> String {
        "Set your split in the Plan tab, or start a workout from Your workouts."
    }

    static func navigationTitle(firstName: String?) -> String {
        if let firstName, !firstName.isEmpty { return firstName }
        return AppBrand.name
    }

    private static func unscheduledSubtitle(
        weekGlance: WorkoutAnalyticsCalculator.WeekAtAGlance?,
        hasCatchUpMakeup: Bool
    ) -> String {
        let weekSuffix: String = {
            guard let glance = weekGlance, glance.completedCount > 0 else { return "" }
            let noun = glance.completedCount == 1 ? "workout" : "workouts"
            return " · \(glance.completedCount) \(noun) this week"
        }()

        if hasCatchUpMakeup {
            return "Nothing scheduled today\(weekSuffix). Catch up on a missed workout below."
        }

        // Heading + detail below already say "Nothing scheduled" and how to set a split.
        guard let glance = weekGlance, glance.completedCount > 0 else { return "" }
        let noun = glance.completedCount == 1 ? "workout" : "workouts"
        return "\(glance.completedCount) \(noun) this week."
    }
}
