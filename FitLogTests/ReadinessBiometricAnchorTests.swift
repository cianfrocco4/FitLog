//
//  ReadinessBiometricAnchorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ReadinessBiometricAnchorTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    @Test func hrv_usesMedianOfSleepWindowSamples() {
        let day = date(2026, 6, 28, 0, 0)
        let sleep = SleepWindow(start: date(2026, 6, 27, 23, 0), end: date(2026, 6, 28, 7, 0))
        let samples = [
            timed(date(2026, 6, 27, 23, 10), 40),
            timed(date(2026, 6, 28, 2, 0), 50),
            timed(date(2026, 6, 28, 6, 30), 70),
            timed(date(2026, 6, 28, 14, 0), 20)
        ]
        let value = ReadinessBiometricAnchor.anchoredHRV(
            samples: samples,
            day: day,
            sleep: sleep,
            firstWorkoutStart: nil,
            now: date(2026, 6, 28, 8, 0),
            calendar: calendar
        )
        #expect(value == 50)
    }

    @Test func hrv_excludesPostWorkoutSample() {
        let day = date(2026, 6, 28, 0, 0)
        let sleep = SleepWindow(start: date(2026, 6, 27, 23, 0), end: date(2026, 6, 28, 7, 0))
        let workoutStart = date(2026, 6, 28, 9, 0)
        let samples = [
            timed(date(2026, 6, 28, 6, 45), 62),
            timed(date(2026, 6, 28, 9, 30), 28)
        ]
        let value = ReadinessBiometricAnchor.anchoredHRV(
            samples: samples,
            day: day,
            sleep: sleep,
            firstWorkoutStart: workoutStart,
            now: date(2026, 6, 28, 12, 0),
            calendar: calendar
        )
        #expect(value == 62)
    }

    @Test func hrv_fallbackWindowWhenNoSleep() {
        let day = date(2026, 6, 28, 0, 0)
        let samples = [
            timed(date(2026, 6, 27, 20, 30), 30),
            timed(date(2026, 6, 27, 22, 0), 48),
            timed(date(2026, 6, 28, 7, 0), 52),
            timed(date(2026, 6, 28, 12, 30), 22)
        ]
        let value = ReadinessBiometricAnchor.anchoredHRV(
            samples: samples,
            day: day,
            sleep: nil,
            firstWorkoutStart: nil,
            now: date(2026, 6, 28, 13, 0),
            calendar: calendar
        )
        #expect(value == 50)
    }

    @Test func hrv_noOvernightSample_usesEarliestPreWorkoutBeforeNoon() {
        let day = date(2026, 6, 28, 0, 0)
        let samples = [
            timed(date(2026, 6, 28, 11, 15), 44),
            timed(date(2026, 6, 28, 11, 45), 41),
            timed(date(2026, 6, 28, 13, 0), 25)
        ]
        let value = ReadinessBiometricAnchor.anchoredHRV(
            samples: samples,
            day: day,
            sleep: nil,
            firstWorkoutStart: date(2026, 6, 28, 11, 50),
            now: date(2026, 6, 28, 14, 0),
            calendar: calendar
        )
        #expect(value == 44)
    }

    @Test func hrv_onlyPostWorkoutOrAfternoonSamples_returnsNil() {
        let day = date(2026, 6, 28, 0, 0)
        let samples = [
            timed(date(2026, 6, 28, 10, 5), 30),
            timed(date(2026, 6, 28, 15, 0), 26),
            timed(date(2026, 6, 27, 16, 0), 55)
        ]
        let value = ReadinessBiometricAnchor.anchoredHRV(
            samples: samples,
            day: day,
            sleep: nil,
            firstWorkoutStart: date(2026, 6, 28, 10, 0),
            now: date(2026, 6, 28, 16, 0),
            calendar: calendar
        )
        #expect(value == nil)
    }

    @Test func sleep_afternoonNapDoesNotReplaceOvernightSession() {
        let overnight = ReadinessSleepSession(
            start: date(2026, 6, 27, 23, 0),
            end: date(2026, 6, 28, 7, 0),
            asleepSeconds: 8 * 3600,
            restorativeSeconds: 3 * 3600
        )
        let nap = ReadinessSleepSession(
            start: date(2026, 6, 28, 13, 0),
            end: date(2026, 6, 28, 16, 30),
            asleepSeconds: 3.5 * 3600,
            restorativeSeconds: 0.5 * 3600
        )
        let chosen = ReadinessBiometricAnchor.mainOvernightSession(
            sessions: [overnight, nap],
            forMorningOf: date(2026, 6, 28, 8, 0),
            calendar: calendar
        )
        #expect(chosen == overnight)
    }

    @Test func rhr_ignoresSamplesAfterNoon_usesMorningMinimum() {
        let samples = [
            timed(date(2026, 6, 28, 6, 0), 54),
            timed(date(2026, 6, 28, 8, 30), 51),
            timed(date(2026, 6, 28, 13, 0), 48)
        ]
        let value = ReadinessBiometricAnchor.anchoredRestingHR(
            samples: samples,
            day: date(2026, 6, 28, 0, 0),
            firstWorkoutStart: nil,
            now: date(2026, 6, 28, 15, 0),
            calendar: calendar
        )
        #expect(value == 51)
    }

    @Test func rhr_fallsBackToPriorEvening() {
        let samples = [
            timed(date(2026, 6, 27, 19, 0), 56),
            timed(date(2026, 6, 27, 21, 30), 53),
            timed(date(2026, 6, 28, 14, 0), 60)
        ]
        let value = ReadinessBiometricAnchor.anchoredRestingHR(
            samples: samples,
            day: date(2026, 6, 28, 0, 0),
            firstWorkoutStart: nil,
            now: date(2026, 6, 28, 15, 0),
            calendar: calendar
        )
        #expect(value == 53)
    }

    @Test func rhr_noneBeforeCutoff_returnsNil() {
        let samples = [
            timed(date(2026, 6, 28, 10, 5), 58),
            timed(date(2026, 6, 28, 13, 0), 57)
        ]
        let value = ReadinessBiometricAnchor.anchoredRestingHR(
            samples: samples,
            day: date(2026, 6, 28, 0, 0),
            firstWorkoutStart: date(2026, 6, 28, 10, 0),
            now: date(2026, 6, 28, 14, 0),
            calendar: calendar
        )
        #expect(value == nil)
    }

    @Test func baseline_isMedianOfDailyAnchoredValues_requiresFiveDays() {
        #expect(ReadinessBiometricAnchor.baselineMedian(dailyValues: [50, 52, 54, 56]) == nil)
        #expect(ReadinessBiometricAnchor.baselineMedian(dailyValues: [40, 50, 60, 70, 80]) == 60)
        #expect(ReadinessBiometricAnchor.baselineMedian(dailyValues: [40, 50, 60, 70, 80, 90]) == 65)
    }

    @Test func baseline_excludesToday() {
        var samples: [ReadinessTimedValue] = []
        for offset in 1...6 {
            let day = calendar.date(byAdding: .day, value: -offset, to: date(2026, 6, 28, 0, 0))!
            samples.append(timed(calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day)!, 50 + Double(offset)))
        }
        samples.append(timed(date(2026, 6, 28, 7, 0), 10))

        let daily = ReadinessBiometricAnchor.dailyAnchoredHRVValues(
            samples: samples,
            morningOf: date(2026, 6, 28, 0, 0),
            calendar: calendar
        )
        #expect(daily.count == 6)
        #expect(!daily.contains(10))
        #expect(ReadinessBiometricAnchor.baselineMedian(dailyValues: daily) == 53.5)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func timed(_ end: Date, _ value: Double) -> ReadinessTimedValue {
        ReadinessTimedValue(start: end.addingTimeInterval(-60), end: end, value: value)
    }
}
