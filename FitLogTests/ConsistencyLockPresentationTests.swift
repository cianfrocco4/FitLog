//
//  ConsistencyLockPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct ConsistencyLockPresentationTests {
    @Test func moreRowAndHomeCopyStayReadable() {
        #expect(MoreTabPresentation.consistencyLock == "Consistency Lock")
        #expect(ConsistencyLockCopy.moreRowHint.localizedCaseInsensitiveContains("pause"))
        let window = ConsistencyLockWindow(
            startDate: Date(timeIntervalSince1970: 1_780_000_000),
            plannedEndDate: Date(timeIntervalSince1970: 1_780_400_000),
            reason: .travel
        )
        #expect(ConsistencyLockPresentation.moreRowValue(active: window) == "Travel")
        #expect(ConsistencyLockPresentation.moreRowValue(active: nil) == nil)
        let label = ConsistencyLockPresentation.homeAccessibilityLabel(window: window)
        #expect(label.localizedCaseInsensitiveContains("Travel"))
        #expect(label.localizedCaseInsensitiveContains("streak frozen"))
        #expect(ConsistencyLockCopy.homeHeadline(reason: .injuryRecovery).contains("Injury recovery"))
    }

    @Test func autoExpiredHistoryShowsPlannedEndDateNotTheFollowingDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 10, calendar: calendar),
            plannedEndDate: day(2026, 6, 12, calendar: calendar),
            endedAt: day(2026, 6, 13, calendar: calendar),
            reason: .travel,
            calendar: calendar
        )
        let subtitle = ConsistencyLockCopy.historySubtitle(window: window, calendar: calendar)
        let plannedEnd = ConsistencyLockCopy.formattedDay(day(2026, 6, 12, calendar: calendar), calendar: calendar)
        let expiryDay = ConsistencyLockCopy.formattedDay(day(2026, 6, 13, calendar: calendar), calendar: calendar)
        #expect(subtitle.contains(plannedEnd))
        #expect(!subtitle.contains(expiryDay))
        #expect(
            ConsistencyLockCopy.historyDisplayEnd(window: window, calendar: calendar)
                == day(2026, 6, 12, calendar: calendar)
        )
    }

    @Test func manuallyEndedEarlyHistoryKeepsActualResumeDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 10, calendar: calendar),
            plannedEndDate: day(2026, 6, 16, calendar: calendar),
            endedAt: day(2026, 6, 12, calendar: calendar, hour: 9),
            reason: .other,
            calendar: calendar
        )
        let subtitle = ConsistencyLockCopy.historySubtitle(window: window, calendar: calendar)
        let resumeDay = ConsistencyLockCopy.formattedDay(day(2026, 6, 12, calendar: calendar), calendar: calendar)
        let plannedEnd = ConsistencyLockCopy.formattedDay(day(2026, 6, 16, calendar: calendar), calendar: calendar)
        #expect(subtitle.contains(resumeDay))
        #expect(!subtitle.contains(plannedEnd))
        #expect(
            calendar.isDate(
                ConsistencyLockCopy.historyDisplayEnd(window: window, calendar: calendar),
                inSameDayAs: day(2026, 6, 12, calendar: calendar)
            )
        )
    }

    @Test func backupDecodeWithoutConsistencyLockKeyStaysCompatible() throws {
        let json = """
        {
          "schemaVersion": 6,
          "exercises": [],
          "workouts": [],
          "sessions": [],
          "program": {
            "anchorDayKey": "2026-06-10",
            "cycleEntries": [],
            "dayOverrides": {}
          },
          "displayNames": {}
        }
        """.data(using: .utf8)!
        let snapshot = try JSONDecoder().decode(BackupSnapshot.self, from: json)
        #expect(snapshot.consistencyLock == nil)
        #expect(snapshot.trainingLimitations == nil)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar, hour: Int = 0) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return calendar.date(from: components)!
    }
}
