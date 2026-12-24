//
//  ConsistencyLockPromptPolicy.swift
//  FitLog
//
//  Missed planned-day counting and dismissible Consistency Lock prompt rules.
//

import Foundation

struct ConsistencyLockPromptDaySnapshot: Equatable, Sendable {
    var dayKey: String
    var date: Date
    var isPlannedWorkout: Bool
    var hasCompletedWorkout: Bool
    var isPaused: Bool
}

struct ConsistencyLockPromptPresentation: Equatable, Sendable {
    var isVisible: Bool
    var title: String
    var subtitle: String
    var actionTitle: String
    var dismissTitle: String
    var accessibilityLabel: String
    var accessibilityHint: String
    var windowFingerprint: String

    static let hidden = ConsistencyLockPromptPresentation(
        isVisible: false,
        title: "",
        subtitle: "",
        actionTitle: "",
        dismissTitle: "",
        accessibilityLabel: "",
        accessibilityHint: "",
        windowFingerprint: ""
    )
}

enum ConsistencyLockPromptPolicy {
    static let missedDayThreshold = 2
    static let lookbackDayCount = 14
    static let actionTitle = "Turn on Consistency Lock"
    static let dismissTitle = "Not now"
    static let actionHint = "Opens Consistency Lock so you can pause without breaking your streak"

    static func missedPlannedDayKeys(
        days: [ConsistencyLockPromptDaySnapshot],
        now: Date,
        calendar: Calendar = .current
    ) -> [String] {
        let today = calendar.startOfDay(for: now)
        return days
            .filter { snapshot in
                calendar.startOfDay(for: snapshot.date) < today
                    && snapshot.isPlannedWorkout
                    && !snapshot.hasCompletedWorkout
                    && !snapshot.isPaused
            }
            .map(\.dayKey)
            .sorted()
    }

    static func windowFingerprint(missedDayKeys: [String]) -> String {
        missedDayKeys.sorted().joined(separator: ",")
    }

    static func shouldShowPrompt(
        missedDayKeys: [String],
        isLockActive: Bool,
        dismissedDayKeys: Set<String>?
    ) -> Bool {
        guard !isLockActive else { return false }
        guard missedDayKeys.count >= missedDayThreshold else { return false }
        guard let dismissedDayKeys else { return true }
        return !Set(missedDayKeys).isSubset(of: dismissedDayKeys)
    }

    static func presentation(
        missedDayKeys: [String],
        isLockActive: Bool,
        dismissedDayKeys: Set<String>?
    ) -> ConsistencyLockPromptPresentation {
        let fingerprint = windowFingerprint(missedDayKeys: missedDayKeys)
        guard shouldShowPrompt(
            missedDayKeys: missedDayKeys,
            isLockActive: isLockActive,
            dismissedDayKeys: dismissedDayKeys
        ) else {
            return .hidden
        }
        let count = missedDayKeys.count
        let title = "Pause without breaking your streak"
        let subtitle = "You missed \(count) planned day\(count == 1 ? "" : "s"). Consistency Lock freezes the streak until you resume."
        return ConsistencyLockPromptPresentation(
            isVisible: true,
            title: title,
            subtitle: subtitle,
            actionTitle: actionTitle,
            dismissTitle: dismissTitle,
            accessibilityLabel: "\(title). \(subtitle)",
            accessibilityHint: actionHint,
            windowFingerprint: fingerprint
        )
    }

    static func lookbackSnapshots(
        now: Date,
        calendar: Calendar = .current,
        schedule: (Date) -> ResolvedScheduleDay,
        completedSessionDates: [Date],
        pausedDays: Set<Date>
    ) -> [ConsistencyLockPromptDaySnapshot] {
        let today = calendar.startOfDay(for: now)
        let completedStarts = Set(completedSessionDates.map { calendar.startOfDay(for: $0) })
        let pausedStarts = Set(pausedDays.map { calendar.startOfDay(for: $0) })
        var snapshots: [ConsistencyLockPromptDaySnapshot] = []
        for offset in 1...lookbackDayCount {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let start = calendar.startOfDay(for: date)
            let resolved = schedule(start)
            let planned: Bool = {
                if case .workout = resolved { return true }
                return false
            }()
            snapshots.append(
                ConsistencyLockPromptDaySnapshot(
                    dayKey: TrainingProgramState.dayKey(for: start, calendar: calendar),
                    date: start,
                    isPlannedWorkout: planned,
                    hasCompletedWorkout: completedStarts.contains(start),
                    isPaused: pausedStarts.contains(start)
                )
            )
        }
        return snapshots
    }
}
