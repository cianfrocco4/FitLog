//
//  ConsistencyLockStreakEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct ConsistencyLockStreakEngineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func unpausedMissedDayStillBreaksStreak() {
        let trained: Set<Date> = [day(2026, 6, 10), day(2026, 6, 11), day(2026, 6, 13)]
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [],
            referenceDate: day(2026, 6, 13, hour: 18),
            calendar: calendar
        )
        #expect(streak == 1)
    }

    @Test func activePauseBridgesWithoutInflatingCount() {
        let trained: Set<Date> = [day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 10)]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 11),
            plannedEndDate: day(2026, 6, 14),
            reason: .plannedBreak,
            calendar: calendar
        )
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 13, hour: 12),
            calendar: calendar
        )
        #expect(streak == 3)
    }

    @Test func completedPastPauseKeepsStreakAcrossWindow() {
        let trained: Set<Date> = [
            day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 10),
            day(2026, 6, 15)
        ]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 11),
            plannedEndDate: day(2026, 6, 14),
            endedAt: day(2026, 6, 15),
            reason: .travel,
            calendar: calendar
        )
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 15, hour: 20),
            calendar: calendar
        )
        #expect(streak == 4)
    }

    @Test func adjacentMissedDayOutsidePauseBreaksStreak() {
        let trained: Set<Date> = [day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 13)]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 11),
            plannedEndDate: day(2026, 6, 11),
            endedAt: day(2026, 6, 12),
            reason: .plannedBreak,
            calendar: calendar
        )
        // June 10 is untrained and outside the pause, so it still breaks the streak.
        let bridging = ConsistencyLockCalendar.bridgingDays(
            windows: [window],
            trainedDays: trained,
            asOf: day(2026, 6, 13, hour: 18),
            calendar: calendar
        )
        #expect(bridging.contains(day(2026, 6, 11)))
        #expect(!bridging.contains(day(2026, 6, 10)))
        #expect(!bridging.contains(day(2026, 6, 12)))
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 13, hour: 18),
            calendar: calendar
        )
        #expect(streak == 1)
    }

    @Test func pauseCoveredDaysPreserveStreakWithoutAdjacentForgiveness() {
        let trained: Set<Date> = [
            day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 10),
            day(2026, 6, 15)
        ]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 11),
            plannedEndDate: day(2026, 6, 14),
            endedAt: day(2026, 6, 15),
            reason: .travel,
            calendar: calendar
        )
        let bridging = ConsistencyLockCalendar.bridgingDays(
            windows: [window],
            trainedDays: trained,
            asOf: day(2026, 6, 15, hour: 20),
            calendar: calendar
        )
        #expect(bridging.contains(day(2026, 6, 11)))
        #expect(bridging.contains(day(2026, 6, 14)))
        #expect(!bridging.contains(day(2026, 6, 10)))
        #expect(!bridging.contains(day(2026, 6, 15)))
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 15, hour: 20),
            calendar: calendar
        )
        #expect(streak == 4)
    }

    @Test func multiDayTravelPauseBridgesDayAndWeekStreaks() {
        let trained: Set<Date> = [
            day(2026, 6, 1), day(2026, 6, 2), day(2026, 6, 3),
            day(2026, 6, 4), day(2026, 6, 5),
            day(2026, 6, 16)
        ]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 6),
            plannedEndDate: day(2026, 6, 15),
            endedAt: day(2026, 6, 16),
            reason: .travel,
            calendar: calendar
        )
        let dayCount = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 16, hour: 19),
            calendar: calendar
        )
        #expect(dayCount == 6)

        let weekCount = ConsistencyLockStreakEngine.weekStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 16, hour: 19),
            calendar: calendar
        )
        #expect(weekCount == 2)
    }

    @Test func earlyManualResumeKeepsHistoricalBridge() {
        let trained: Set<Date> = [day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 12)]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 10),
            plannedEndDate: day(2026, 6, 16),
            endedAt: day(2026, 6, 12, hour: 9),
            reason: .other,
            calendar: calendar
        )
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 12, hour: 18),
            calendar: calendar
        )
        #expect(streak == 3)
    }

    @Test func workoutLoggedDuringPauseCountsOnce() {
        let trained: Set<Date> = [day(2026, 6, 8), day(2026, 6, 9), day(2026, 6, 12)]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 10),
            plannedEndDate: day(2026, 6, 16),
            endedAt: day(2026, 6, 12),
            reason: .travel,
            calendar: calendar
        )
        let paused = ConsistencyLockCalendar.pausedDays(
            windows: [window],
            asOf: day(2026, 6, 12, hour: 20),
            calendar: calendar
        )
        #expect(!paused.contains(day(2026, 6, 12)))
        let streak = ConsistencyLockStreakEngine.dayStreak(
            trainedDays: trained,
            windows: [window],
            referenceDate: day(2026, 6, 12, hour: 20),
            calendar: calendar
        )
        #expect(streak == 3)
    }

    @Test func historyStreakWithoutYesterdayGraceStillBridgesPause() {
        let trained: Set<Date> = [day(2026, 6, 10), day(2026, 6, 11)]
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 12),
            reason: .plannedBreak,
            calendar: calendar
        )
        let pausedToday = HistoryAggregator.currentTrainingStreak(
            trainedDays: trained,
            calendar: calendar,
            referenceDate: day(2026, 6, 13, hour: 10),
            pauseWindows: [window]
        )
        #expect(pausedToday == 2)

        let unpausedToday = HistoryAggregator.currentTrainingStreak(
            trainedDays: trained,
            calendar: calendar,
            referenceDate: day(2026, 6, 13, hour: 10),
            pauseWindows: []
        )
        #expect(unpausedToday == 0)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return calendar.date(from: components)!
    }
}
