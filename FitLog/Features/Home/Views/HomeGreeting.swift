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
    /// When a session is already logged today, that takes priority over start/catch-up copy.
    static func contextualSubtitle(
        plan: ResolvedScheduleDay,
        weekGlance: DataManager.WeekAtAGlance?,
        scheduledWorkoutName: String?,
        hasCatchUpMakeup: Bool = false,
        trainedTodayWorkoutName: String? = nil
    ) -> String {
        let trainedName = cleanedName(trainedTodayWorkoutName)
        switch plan {
        case .rest:
            if let trainedName {
                return "Rest day — you already logged \(trainedName) today."
            }
            if let glance = weekGlance, glance.completedCount > 0 {
                return "Rest day — you've logged \(glance.completedCount) workout\(pluralS(glance.completedCount)) this week."
            }
            return "Rest day — recovery is part of the program."
        case .unscheduled:
            if let trainedName {
                if let glance = weekGlance, glance.completedCount > 0 {
                    return "You already logged \(trainedName) today · \(glance.completedCount) workout\(pluralS(glance.completedCount)) this week."
                }
                return "You already logged \(trainedName) today."
            }
            return unscheduledSubtitle(weekGlance: weekGlance, hasCatchUpMakeup: hasCatchUpMakeup)
        case .workout:
            if let trainedName {
                return "You already logged \(trainedName) today."
            }
            if let name = cleanedName(scheduledWorkoutName) {
                return "\(name) is on the schedule today."
            }
            return "You have a workout planned for today."
        }
    }

    /// Extra heading under the date. Hidden when a catch-up workout is already the
    /// focus of the card (subtitle carries that message). Still shown when the user
    /// already trained so the card says "Already trained today" instead of looking empty.
    static func showsUnscheduledEmptyHeading(
        plan: ResolvedScheduleDay,
        hasCatchUpMakeup: Bool,
        trainedTodayWorkoutName: String? = nil
    ) -> Bool {
        guard case .unscheduled = plan else { return false }
        if cleanedName(trainedTodayWorkoutName) != nil { return true }
        return !hasCatchUpMakeup
    }

    static func unscheduledEmptyHeading(trainedToday: Bool = false) -> String {
        trainedToday ? "Already trained today" : "Nothing scheduled"
    }

    static func unscheduledEmptyDetail(trainedTodayWorkoutName: String? = nil) -> String {
        if let name = cleanedName(trainedTodayWorkoutName) {
            return "You logged \(name). Start another workout below if you want a second session."
        }
        return "Set your split in the Plan tab, or start a workout below."
    }

    static func restDayDetail(trainedTodayWorkoutName: String? = nil) -> String {
        if let name = cleanedName(trainedTodayWorkoutName) {
            return "You still logged \(name) today. Recovery can stay on the calendar."
        }
        return "Recovery is part of the program. Adjust today in the Plan tab if needed."
    }

    static func navigationTitle(firstName: String?) -> String {
        if let firstName, !firstName.isEmpty { return firstName }
        return AppBrand.name
    }

    private static func unscheduledSubtitle(
        weekGlance: DataManager.WeekAtAGlance?,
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

    private static func cleanedName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func pluralS(_ count: Int) -> String {
        count == 1 ? "" : "s"
    }
}
