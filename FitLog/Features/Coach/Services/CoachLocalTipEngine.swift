//
//  CoachLocalTipEngine.swift
//  FitLog
//
//  Pure, deterministic tip selection. No network, model, or HealthKit access.
//

import Foundation

struct CoachLocalTipEngine: Sendable {
    func tip(for input: CoachLocalTipInput) -> CoachLocalTip {
        if input.completedSessionCount == 0 {
            return newUserTip(hasSavedWorkoutsOrProgram: input.hasSavedWorkoutsOrProgram)
        }
        if input.readiness?.band == .low, let readiness = input.readiness {
            return lowReadinessTip(readiness)
        }
        if let name = input.flaggedAvoidExerciseName, !name.isEmpty {
            let region = input.flaggedAvoidRegionTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            let regionPhrase = (region?.isEmpty == false) ? region! : "saved"
            return make(
                kind: .limitationSwap,
                title: "Swap a flagged exercise",
                message: "Today's plan includes \(name), which matches your \(regionPhrase) limitation. You can swap it from the workout.",
                systemImage: "arrow.left.arrow.right"
            )
        }
        if let lastSessionDate = input.lastSessionDate {
            let days = Self.calendarDays(from: lastSessionDate, to: input.now, calendar: input.calendar)
            if days >= 8 {
                return returnAfterGapTip(days: days)
            }
        }
        let streak = recentTrainingStreak(input)
        if streak >= 4 {
            return consecutiveDaysTip(count: streak, usesWeeklyCount: false)
        }
        if input.sessionsLast7Days >= 6 {
            return consecutiveDaysTip(count: input.sessionsLast7Days, usesWeeklyCount: true)
        }
        if let bucket = balanceBucket(input) {
            return balanceTip(bucket: bucket)
        }
        if let progression = input.progressionCandidate {
            return progressionTip(progression, unit: input.weightUnit)
        }
        return consistencyTip(input)
    }

    // MARK: - Rules

    private func newUserTip(hasSavedWorkoutsOrProgram: Bool) -> CoachLocalTip {
        var message = "Start a workout from Home, log a few sets, and your tip will adapt to what you train."
        if !hasSavedWorkoutsOrProgram {
            message += " Templates like Push A are a quick way to begin."
        }
        return make(
            kind: .newUser,
            title: "Log your first workout",
            message: message,
            systemImage: "figure.strengthtraining.traditional"
        )
    }

    private func lowReadinessTip(_ readiness: CoachTipReadiness) -> CoachLocalTip {
        make(
            kind: .lowReadiness,
            title: "Take it a little easier today",
            message: "Your readiness is \(readiness.score)/100 today. A lighter session, technique work, or an easy Zone 2 day all keep you moving.",
            systemImage: "leaf"
        )
    }

    private func returnAfterGapTip(days: Int) -> CoachLocalTip {
        make(
            kind: .returnAfterGap,
            title: "Welcome back",
            message: "It's been \(days) \(Self.dayWord(days)) since your last session. Ease back in with about 10% less load than last time and focus on clean reps.",
            systemImage: "hand.wave"
        )
    }

    private func consecutiveDaysTip(count: Int, usesWeeklyCount: Bool) -> CoachLocalTip {
        let lead = usesWeeklyCount
            ? "That's \(count) training days in the last 7 days."
            : "That's \(count) training days in a row."
        return make(
            kind: .consecutiveDays,
            title: "You've trained hard this week",
            message: "\(lead) A rest or light day now helps you come back stronger.",
            systemImage: "figure.walk"
        )
    }

    private func balanceTip(bucket: String) -> CoachLocalTip {
        make(
            kind: .balance,
            title: "Balance your week",
            message: "No \(bucket) work logged in the last 14 days. Adding a \(bucket) session would round out your training.",
            systemImage: "scalemass"
        )
    }

    private func progressionTip(_ progression: CoachTipProgression, unit: WeightDisplayUnit) -> CoachLocalTip {
        let shown = WeightStoreConversion.formatDisplay(
            WeightStoreConversion.displayValue(storedPounds: progression.suggestedWeightPounds, unit: unit)
        )
        let reps = progression.targetReps.trimmingCharacters(in: .whitespacesAndNewlines)
        let repPhrase = reps.isEmpty ? "your target reps" : "\(reps) reps"
        let suffix = ". Next time, try \(shown) \(unit.shortLabel) for \(repPhrase)."
        let prefix = "You hit the top of your rep range on "
        let rawName = progression.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = rawName.isEmpty ? "this exercise" : rawName
        let budget = 160 - prefix.count - suffix.count
        let displayName: String
        if budget >= name.count {
            displayName = name
        } else if budget > 1 {
            let end = name.index(name.startIndex, offsetBy: budget - 1)
            displayName = String(name[..<end]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        } else {
            displayName = "this exercise"
        }
        return make(
            kind: .progression,
            title: "Ready to progress",
            message: prefix + displayName + suffix,
            systemImage: "arrow.up.circle"
        )
    }

    private func consistencyTip(_ input: CoachLocalTipInput) -> CoachLocalTip {
        let message: String
        if input.sessionsLast7Days > 0 {
            let count = input.sessionsLast7Days
            message = "You've logged \(count) \(Self.sessionWord(count)) in the last 7 days. Repeating your last workout and matching or beating one set keeps progress steady."
        } else if let lastSessionDate = input.lastSessionDate {
            let days = Self.calendarDays(from: lastSessionDate, to: input.now, calendar: input.calendar)
            if days == 0 {
                message = "Your last session was today. Pick your next workout and aim to match last time."
            } else {
                message = "Your last session was \(days) \(Self.dayWord(days)) ago. Pick your next workout and aim to match last time."
            }
        } else {
            message = "Pick your next workout and aim to match last time."
        }
        return make(
            kind: .consistency,
            title: "Keep the streak going",
            message: message,
            systemImage: "flame"
        )
    }

    // MARK: - Matching

    private func recentTrainingStreak(_ input: CoachLocalTipInput) -> Int {
        let calendar = input.calendar
        let days = Set(input.trainedDays.map { calendar.startOfDay(for: $0) })
        let today = calendar.startOfDay(for: input.now)
        let todayStreak = consecutiveCount(endingOn: today, trainedDays: days, calendar: calendar)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else {
            return todayStreak
        }
        let yesterdayStreak = consecutiveCount(endingOn: yesterday, trainedDays: days, calendar: calendar)
        return max(todayStreak, yesterdayStreak)
    }

    private func consecutiveCount(endingOn day: Date, trainedDays: Set<Date>, calendar: Calendar) -> Int {
        var count = 0
        var cursor = calendar.startOfDay(for: day)
        while trainedDays.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = calendar.startOfDay(for: previous)
        }
        return count
    }

    /// First of Push / Pull / Legs with no hard sets, when some other bucket has at least 6.
    private func balanceBucket(_ input: CoachLocalTipInput) -> String? {
        guard input.completedSessionCount >= 3 else { return nil }
        let ordered = ExerciseCategoryGrouping.bucketOrder.filter { $0 != "Core" && $0 != "Other" }
        guard let missing = ordered.first(where: { (input.bucketHardSets14d[$0] ?? 0) == 0 }) else {
            return nil
        }
        let anotherHasVolume = input.bucketHardSets14d.contains { key, count in
            key != missing && count >= 6
        }
        return anotherHasVolume ? missing : nil
    }

    private static func calendarDays(from earlier: Date, to later: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: earlier)
        let end = calendar.startOfDay(for: later)
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        return max(0, days)
    }

    private static func dayWord(_ count: Int) -> String {
        count == 1 ? "day" : "days"
    }

    private static func sessionWord(_ count: Int) -> String {
        count == 1 ? "session" : "sessions"
    }

    private func make(
        kind: CoachLocalTipKind,
        title: String,
        message: String,
        systemImage: String
    ) -> CoachLocalTip {
        CoachLocalTip(
            kind: kind,
            title: Self.clip(title, limit: 32),
            message: Self.clip(message, limit: 160),
            systemImage: systemImage
        )
    }

    private static func clip(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        guard limit > 1 else { return String(text.prefix(max(0, limit))) }
        let end = text.index(text.startIndex, offsetBy: limit - 1)
        return String(text[..<end]) + "…"
    }
}
