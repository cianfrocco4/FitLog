//
//  WeeklyRecapWeekCaptionTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct WeeklyRecapWeekCaptionTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    @Test func rangeLine_formatsInclusiveISOWeek() {
        let weekStart = date(2026, 12, 21, 0)
        let weekEndExclusive = date(2026, 12, 28, 0)
        #expect(
            WeeklyRecapWeekCaption.rangeLine(
                weekStart: weekStart,
                weekEndExclusive: weekEndExclusive,
                calendar: utc
            ) == "Dec 21–27"
        )
    }

    @Test func rangeLine_crossesMonthBoundary() {
        let weekStart = date(2026, 11, 30, 0)
        let weekEndExclusive = date(2026, 12, 7, 0)
        #expect(
            WeeklyRecapWeekCaption.rangeLine(
                weekStart: weekStart,
                weekEndExclusive: weekEndExclusive,
                calendar: utc
            ) == "Nov 30–Dec 6"
        )
    }

    @Test func detailLine_prefixesSessionsWithTheWeekRange() {
        let recap = WeeklyRecap(
            weekKey: "2026-W52",
            weekStart: date(2026, 12, 21, 0),
            weekEndExclusive: date(2026, 12, 28, 0),
            sessionsCompleted: 3,
            sessionsPlanned: 4,
            volumeLbRep: 0,
            volumePriorWeekLbRep: 0,
            volumeDeltaFraction: nil,
            prCount: 0,
            prHighlight: nil,
            topMuscles: [],
            dayStreak: 0,
            consistencyLockActive: false,
            consistencyLockReasonTitle: nil,
            isEmptyWeek: false,
            headline: "Weekly recap",
            sessionsLine: "3 of 4 planned sessions.",
            volumeLine: "Volume —",
            prLine: "0 PRs",
            musclesLine: "Top muscles: —",
            streakLine: "No streak yet.",
            consistencyLine: nil
        )
        #expect(recap.listDetailLine(calendar: utc) == "Dec 21–27 · 3 of 4 planned sessions.")
        #expect(recap.weekRangeLine(calendar: utc) == "Dec 21–27")
    }

    @Test func shareModel_usesReadableWeekRange() {
        let recap = WeeklyRecap(
            weekKey: "2026-W52",
            weekStart: date(2026, 12, 21, 0),
            weekEndExclusive: date(2026, 12, 28, 0),
            sessionsCompleted: 3,
            sessionsPlanned: 4,
            volumeLbRep: 10_000,
            volumePriorWeekLbRep: 8_000,
            volumeDeltaFraction: 0.25,
            prCount: 2,
            prHighlight: "Bench Press 185 lb",
            topMuscles: [WeeklyRecapMuscleShare(name: "Chest", volumeLbRep: 4000)],
            dayStreak: 8,
            consistencyLockActive: false,
            consistencyLockReasonTitle: nil,
            isEmptyWeek: false,
            headline: "Weekly recap",
            sessionsLine: "3 of 4 planned sessions.",
            volumeLine: "Volume 10000 lb·rep.",
            prLine: "2 PRs",
            musclesLine: "Top muscles: Chest.",
            streakLine: "8-day streak.",
            consistencyLine: nil
        )
        let model = WeeklyMomentumShareCardModel.make(from: recap, unit: .pounds, calendar: utc)
        #expect(model.weekKey == "2026-W52")
        #expect(model.weekRangeLine == "Dec 21–27")
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = utc
        components.timeZone = utc.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }
}
