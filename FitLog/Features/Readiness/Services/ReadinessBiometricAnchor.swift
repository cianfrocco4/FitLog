//
//  ReadinessBiometricAnchor.swift
//  FitLog
//
//  Pure overnight/morning biometric selection for daily readiness.
//  HealthKit-free so windowing, cutoffs, and baselines stay unit-testable.
//

import Foundation

struct ReadinessTimedValue: Equatable, Sendable {
    let start: Date
    let end: Date
    let value: Double
}

struct SleepWindow: Equatable, Sendable {
    let start: Date
    let end: Date
}

struct ReadinessSleepSession: Equatable, Sendable {
    let start: Date
    let end: Date
    let asleepSeconds: Double
    let restorativeSeconds: Double

    var window: SleepWindow { SleepWindow(start: start, end: end) }
}

enum ReadinessBiometricAnchor {
    static let minimumOvernightAsleepSeconds: TimeInterval = 3 * 3600
    static let sleepSessionGap: TimeInterval = 3 * 3600
    static let minimumBaselineDays = 5

    /// Overnight HRV window: sleep bounds expanded by 30 minutes before and 60 minutes after,
    /// otherwise `[yesterday 21:00, today 11:00]` in the given calendar.
    static func overnightWindow(
        forMorningOf day: Date,
        sleep: SleepWindow?,
        calendar: Calendar
    ) -> (start: Date, end: Date) {
        if let sleep {
            return (
                sleep.start.addingTimeInterval(-30 * 60),
                sleep.end.addingTimeInterval(60 * 60)
            )
        }
        let dayStart = calendar.startOfDay(for: day)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: dayStart) ?? dayStart
        let start = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: yesterday) ?? yesterday
        let end = calendar.date(bySettingHour: 11, minute: 0, second: 0, of: dayStart) ?? dayStart
        return (start, end)
    }

    /// Qualification window for the main overnight sleep session: `[yesterday 18:00, today 14:00]`.
    static func overnightSleepQualificationWindow(
        forMorningOf day: Date,
        calendar: Calendar
    ) -> (start: Date, end: Date) {
        let dayStart = calendar.startOfDay(for: day)
        let start = calendar.date(byAdding: .hour, value: -6, to: dayStart) ?? dayStart.addingTimeInterval(-6 * 3600)
        let end = calendar.date(byAdding: .hour, value: 14, to: dayStart) ?? dayStart.addingTimeInterval(14 * 3600)
        return (start, end)
    }

    /// Merge overlapping asleep intervals, then split sessions on gaps longer than 3 hours.
    static func sleepSessions(
        fromAsleepIntervals intervals: [(start: Date, end: Date)],
        restorativeIntervals: [(start: Date, end: Date)] = []
    ) -> [ReadinessSleepSession] {
        let sorted = intervals
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }
        guard !sorted.isEmpty else { return [] }

        var merged: [(start: Date, end: Date)] = []
        for interval in sorted {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1] = (last.start, max(last.end, interval.end))
            } else {
                merged.append(interval)
            }
        }

        var grouped: [[(start: Date, end: Date)]] = []
        var current: [(start: Date, end: Date)] = []
        for interval in merged {
            if let last = current.last, interval.start.timeIntervalSince(last.end) > sleepSessionGap {
                grouped.append(current)
                current = [interval]
            } else {
                current.append(interval)
            }
        }
        if !current.isEmpty {
            grouped.append(current)
        }

        return grouped.compactMap { sessionIntervals in
            guard let sessionStart = sessionIntervals.first?.start,
                  let sessionEnd = sessionIntervals.last?.end else { return nil }
            let asleepSeconds = sessionIntervals.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
            guard asleepSeconds > 0 else { return nil }
            var restorativeSeconds = 0.0
            for sample in restorativeIntervals {
                let overlapStart = max(sample.start, sessionStart)
                let overlapEnd = min(sample.end, sessionEnd)
                guard overlapEnd > overlapStart else { continue }
                restorativeSeconds += overlapEnd.timeIntervalSince(overlapStart)
            }
            return ReadinessSleepSession(
                start: sessionStart,
                end: sessionEnd,
                asleepSeconds: asleepSeconds,
                restorativeSeconds: restorativeSeconds
            )
        }
    }

    /// Longest asleep session (>= 3h) whose end falls in `[yesterday 18:00, today 14:00]`.
    static func mainOvernightSession(
        sessions: [ReadinessSleepSession],
        forMorningOf day: Date,
        calendar: Calendar
    ) -> ReadinessSleepSession? {
        let window = overnightSleepQualificationWindow(forMorningOf: day, calendar: calendar)
        let qualified = sessions.filter { session in
            session.asleepSeconds >= minimumOvernightAsleepSeconds
                && session.end >= window.start
                && session.end <= window.end
        }
        return qualified.max { lhs, rhs in
            if lhs.asleepSeconds == rhs.asleepSeconds {
                return lhs.end < rhs.end
            }
            return lhs.asleepSeconds < rhs.asleepSeconds
        }
    }

    static func anchoredHRV(
        samples: [ReadinessTimedValue],
        day: Date,
        sleep: SleepWindow?,
        firstWorkoutStart: Date?,
        now: Date,
        calendar: Calendar
    ) -> Double? {
        let window = overnightWindow(forMorningOf: day, sleep: sleep, calendar: calendar)
        let overnightValues = samples.compactMap { sample -> Double? in
            guard isUsableMorningSample(sample, firstWorkoutStart: firstWorkoutStart, now: now) else { return nil }
            guard sample.end >= window.start, sample.end <= window.end else { return nil }
            return sample.value
        }
        if let medianValue = median(overnightValues) {
            return medianValue
        }
        return earliestMorningHRV(
            samples: samples,
            day: day,
            firstWorkoutStart: firstWorkoutStart,
            now: now,
            calendar: calendar
        )
    }

    static func anchoredRestingHR(
        samples: [ReadinessTimedValue],
        day: Date,
        firstWorkoutStart: Date?,
        now: Date,
        calendar: Calendar
    ) -> Double? {
        let dayStart = calendar.startOfDay(for: day)
        let noon = localTime(hour: 12, on: dayStart, calendar: calendar)
        let morningUpper = min(noon, firstWorkoutStart ?? noon)
        let morningValues = samples.compactMap { sample -> Double? in
            guard sample.end <= now else { return nil }
            guard sample.end >= dayStart, sample.end <= morningUpper else { return nil }
            if let firstWorkoutStart, sample.end >= firstWorkoutStart { return nil }
            return sample.value
        }
        if let minimum = morningValues.min() {
            return minimum
        }

        let yesterday = calendar.date(byAdding: .day, value: -1, to: dayStart) ?? dayStart
        let eveningStart = localTime(hour: 18, on: yesterday, calendar: calendar)
        let evening = samples.filter { sample in
            sample.end >= eveningStart && sample.end < dayStart && sample.end <= now
        }
        return evening.max { $0.end < $1.end }?.value
    }

    /// Per-day overnight HRV for `d` in `[today-28, today-1]`, using the fallback overnight window.
    static func dailyAnchoredHRVValues(
        samples: [ReadinessTimedValue],
        morningOf day: Date,
        calendar: Calendar
    ) -> [Double] {
        priorDayStarts(before: day, calendar: calendar).compactMap { dayStart in
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
            return anchoredHRV(
                samples: samples,
                day: dayStart,
                sleep: nil,
                firstWorkoutStart: nil,
                now: endOfDay,
                calendar: calendar
            )
        }
    }

    /// Per-day resting HR for `d` in `[today-28, today-1]`.
    static func dailyAnchoredRestingHRValues(
        samples: [ReadinessTimedValue],
        morningOf day: Date,
        calendar: Calendar
    ) -> [Double] {
        priorDayStarts(before: day, calendar: calendar).compactMap { dayStart in
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
            return anchoredRestingHR(
                samples: samples,
                day: dayStart,
                firstWorkoutStart: nil,
                now: endOfDay,
                calendar: calendar
            )
        }
    }

    static func baselineMedian(dailyValues: [Double]) -> Double? {
        guard dailyValues.count >= minimumBaselineDays else { return nil }
        return median(dailyValues)
    }

    /// Median; even counts average the two middle values.
    static func median(_ values: [Double]) -> Double? {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

    static func priorDayStarts(before day: Date, count: Int = 28, calendar: Calendar) -> [Date] {
        let dayStart = calendar.startOfDay(for: day)
        return (1...count).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: dayStart)
        }.reversed()
    }

    // MARK: - Private

    private static func earliestMorningHRV(
        samples: [ReadinessTimedValue],
        day: Date,
        firstWorkoutStart: Date?,
        now: Date,
        calendar: Calendar
    ) -> Double? {
        let dayStart = calendar.startOfDay(for: day)
        let noon = localTime(hour: 12, on: dayStart, calendar: calendar)
        let upper = min(noon, firstWorkoutStart ?? noon)
        let candidates = samples.filter { sample in
            guard isUsableMorningSample(sample, firstWorkoutStart: firstWorkoutStart, now: now) else { return false }
            return sample.end >= dayStart && sample.end < upper
        }
        return candidates.min { $0.end < $1.end }?.value
    }

    private static func isUsableMorningSample(
        _ sample: ReadinessTimedValue,
        firstWorkoutStart: Date?,
        now: Date
    ) -> Bool {
        guard sample.end <= now else { return false }
        if let firstWorkoutStart, sample.end >= firstWorkoutStart { return false }
        return true
    }

    private static func localTime(hour: Int, on dayStart: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayStart) ?? dayStart
    }
}
