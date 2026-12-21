//
//  CoachScheduleSyncTests.swift
//  FitLogTests
//

import XCTest
@testable import FitLog

final class CoachScheduleSyncTests: XCTestCase {

    func testDeselectingDaysSyncsSessionsToRemainingCount() {
        let result = CoachScheduleSync.toggleWeekday(
            2,
            sessions: 4,
            weekdays: [1, 2, 3, 4]
        )
        XCTAssertEqual(result.weekdays.count, 3)
        XCTAssertEqual(result.sessions, 3)
    }

    func testSelectingDaysAutoSyncsSessionsToWeekdayCount() {
        let result = CoachScheduleSync.toggleWeekday(
            5,
            sessions: 2,
            weekdays: [1, 3]
        )
        XCTAssertEqual(result.weekdays.count, 3)
        XCTAssertEqual(result.sessions, 3)
    }

    func testSelectingFirstPreferredDaySyncsSessionsFromEmptySelection() {
        let result = CoachScheduleSync.toggleWeekday(
            2,
            sessions: 4,
            weekdays: []
        )
        XCTAssertEqual(result.weekdays, [2])
        XCTAssertEqual(result.sessions, 1)
    }

    func testSelectingDaysRaisesStaleSessionCount() {
        let result = CoachScheduleSync.toggleWeekday(
            4,
            sessions: 1,
            weekdays: [1, 2, 3]
        )
        XCTAssertEqual(result.weekdays, [1, 2, 3, 4])
        XCTAssertEqual(result.sessions, 4)
    }

    func testClearingAllDaysKeepsSessions() {
        var weekdays: Set<Int> = [1]
        var sessions = 1
        let cleared = CoachScheduleSync.toggleWeekday(1, sessions: sessions, weekdays: weekdays)
        weekdays = cleared.weekdays
        sessions = cleared.sessions
        XCTAssertTrue(weekdays.isEmpty)
        XCTAssertEqual(sessions, 1)
    }

    func testClearingLastDayKeepsHigherSessionCount() {
        let result = CoachScheduleSync.toggleWeekday(
            3,
            sessions: 3,
            weekdays: [3]
        )
        XCTAssertTrue(result.weekdays.isEmpty)
        XCTAssertEqual(result.sessions, 3)
    }

    func testInvalidWeekdayLeavesSelectionAndSyncsSessions() {
        let result = CoachScheduleSync.toggleWeekday(
            9,
            sessions: 2,
            weekdays: [1, 3, 5]
        )
        XCTAssertEqual(result.weekdays, [1, 3, 5])
        XCTAssertEqual(result.sessions, 3)
    }

    func testSelectingAllSevenDaysSyncsSessionsToSeven() {
        var weekdays: Set<Int> = []
        var sessions = 3
        for day in 1 ... 7 {
            let result = CoachScheduleSync.toggleWeekday(day, sessions: sessions, weekdays: weekdays)
            weekdays = result.weekdays
            sessions = result.sessions
            XCTAssertEqual(sessions, weekdays.count)
        }
        XCTAssertEqual(weekdays.count, 7)
        XCTAssertEqual(sessions, 7)
    }

    func testSyncedSessionsMatchesWeekdayCountWhenDaysAreSelected() {
        XCTAssertEqual(CoachScheduleSync.syncedSessions(2, to: Set([1, 3, 5])), 3)
        XCTAssertEqual(CoachScheduleSync.syncedSessions(6, to: [2, 4]), 2)
    }

    func testSyncedSessionsKeepsCountWhenNoWeekdaysAreSelected() {
        XCTAssertEqual(CoachScheduleSync.syncedSessions(4, to: Set<Int>()), 4)
        XCTAssertEqual(CoachScheduleSync.syncedSessions(0, to: Set<Int>()), 1)
        XCTAssertEqual(CoachScheduleSync.syncedSessions(9, to: Set<Int>()), 7)
    }

    func testReconcileClampsMismatchedPrefs() {
        let result = CoachScheduleSync.reconcile(sessions: 5, weekdays: [1, 3])
        XCTAssertEqual(result.sessions, 2)
        XCTAssertEqual(result.weekdays, [1, 3])
    }

    func testReconcileDoesNotAutoBumpSessionsBelowWeekdayCount() {
        let result = CoachScheduleSync.reconcile(sessions: 2, weekdays: [1, 3, 5, 6])
        XCTAssertEqual(result.sessions, 2)
        XCTAssertEqual(result.weekdays, [1, 3, 5, 6])
    }

    func testClampPreservesLowerSessionCountWhenWeekdaysAreSelected() {
        XCTAssertEqual(CoachScheduleSync.clampSessions(2, to: Set([1, 3, 5, 6])), 2)
        XCTAssertEqual(CoachScheduleSync.clampSessions(5, to: Set([1, 3])), 2)
    }

    func testEmptyWeekdaysAllowUpToSeven() {
        XCTAssertEqual(CoachScheduleSync.maxSessions(for: Set<Int>()), 7)
        XCTAssertEqual(CoachScheduleSync.clampSessions(6, to: Set<Int>()), 6)
    }

    func testOrderedWeekdaysRespectFirstWeekday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2 // Monday
        let ordered = CoachScheduleSync.orderedWeekdayNumbers(calendar: calendar)
        XCTAssertEqual(ordered.first, 2)
        XCTAssertEqual(ordered.count, 7)
        XCTAssertEqual(Set(ordered), Set(1 ... 7))
    }
}
