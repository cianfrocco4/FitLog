//
//  WeeklyRecapAvailabilityTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct WeeklyRecapAvailabilityTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    @Test func sundayBeforeSix_isOutsideTheWindow() {
        let sundayAfternoon = date(2026, 12, 27, 17, calendar: utc)
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: sundayAfternoon, calendar: utc) == false)
    }

    @Test func sundayEveningThroughWednesday_isInsideTheWindow() {
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: date(2026, 12, 27, 18, calendar: utc), calendar: utc))
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: date(2026, 12, 28, 9, calendar: utc), calendar: utc))
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: date(2026, 12, 30, 21, calendar: utc), calendar: utc))
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: date(2026, 12, 31, 10, calendar: utc), calendar: utc) == false)
    }

    @Test func recapWeek_onSundayEveningAndMonday_isTheWeekThatJustClosed() {
        let sunday = date(2026, 12, 27, 19, calendar: utc)
        let monday = date(2026, 12, 28, 9, calendar: utc)
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: sunday, calendar: utc), calendar: utc) == "2026-W52")
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: monday, calendar: utc), calendar: utc) == "2026-W52")
    }

    @Test func recapWeek_onTuesdayAndWednesday_staysOnTheClosedWeek() {
        let tuesday = date(2026, 12, 29, 9, calendar: utc)
        let wednesday = date(2026, 12, 30, 21, calendar: utc)
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: tuesday, calendar: utc), calendar: utc) == "2026-W52")
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: wednesday, calendar: utc), calendar: utc) == "2026-W52")
    }

    @Test func recapWeek_onThursday_stillUsesTheMostRecentSunday() {
        let thursday = date(2026, 12, 31, 10, calendar: utc)
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: thursday, calendar: utc), calendar: utc) == "2026-W52")
    }

    @Test func recapWeek_doesNotJumpToTheInProgressISOWeekOnTuesday() {
        let tuesday = date(2026, 12, 29, 9, calendar: utc)
        #expect(WeeklyRecapAvailability.weekKey(for: tuesday, calendar: utc) == "2026-W53")
        #expect(WeeklyRecapAvailability.weekKey(for: WeeklyRecapAvailability.recapWeekContaining(now: tuesday, calendar: utc), calendar: utc) == "2026-W52")
    }

    @Test func isoWeekKey_rollsOverAfterSunday() {
        let sunday = date(2026, 12, 27, 19, calendar: utc)
        let nextMonday = date(2026, 12, 28, 9, calendar: utc)
        #expect(WeeklyRecapAvailability.weekKey(for: sunday, calendar: utc) == "2026-W52")
        #expect(WeeklyRecapAvailability.weekKey(for: nextMonday, calendar: utc) == "2026-W53")
    }

    @Test func timezone_usesLocalSundayEvening() {
        // 18:00 Tokyo on Sunday 27 Dec 2026 is 09:00 UTC, still Sunday evening locally.
        var components = DateComponents()
        components.calendar = tokyo
        components.timeZone = tokyo.timeZone
        components.year = 2026
        components.month = 12
        components.day = 27
        components.hour = 18
        let tokyoSundayEvening = components.date!
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: tokyoSundayEvening, calendar: tokyo))
        #expect(WeeklyRecapAvailability.isInAvailabilityWindow(now: tokyoSundayEvening, calendar: utc) == false)
    }

    @Test func dismissedWeek_hidesHomeBannerInsideTheWindow() {
        let sunday = date(2026, 12, 27, 19, calendar: utc)
        #expect(
            WeeklyRecapAvailability.shouldShowHomeBanner(
                now: sunday,
                calendar: utc,
                isDismissed: false
            )
        )
        #expect(
            WeeklyRecapAvailability.shouldShowHomeBanner(
                now: sunday,
                calendar: utc,
                isDismissed: true
            ) == false
        )
    }

    @Test func nextBannerRefresh_fromSundayAfternoon_isSixPM() {
        let sundayAfternoon = date(2026, 12, 27, 17, calendar: utc)
        let next = WeeklyRecapAvailability.nextBannerRefreshDate(after: sundayAfternoon, calendar: utc)
        #expect(utc.component(.hour, from: next) == 18)
        #expect(utc.component(.day, from: next) == 27)
    }

    @Test func nextSundayEvening_fromThursday_landsOnTheComingSunday() {
        let thursday = date(2026, 12, 24, 15, calendar: utc)
        let fire = WeeklyRecapAvailability.nextSundayEvening(after: thursday, calendar: utc)
        #expect(utc.component(.weekday, from: fire) == 1)
        #expect(utc.component(.hour, from: fire) == 18)
        #expect(utc.component(.day, from: fire) == 27)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, calendar: Calendar) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }
}
