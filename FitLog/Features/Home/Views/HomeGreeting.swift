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

    static func contextualSubtitle(
        plan: ResolvedScheduleDay,
        weekGlance: DataManager.WeekAtAGlance?,
        scheduledWorkoutName: String?,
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
            if let glance = weekGlance, glance.completedCount > 0 {
                return "Nothing on the calendar today · \(glance.completedCount) workout\(pluralS(glance.completedCount)) this week."
            }
            return "Nothing scheduled — pick a workout below or set your split in Plan."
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

    static func navigationTitle(firstName: String?) -> String {
        if let firstName, !firstName.isEmpty { return firstName }
        return AppBrand.name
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
