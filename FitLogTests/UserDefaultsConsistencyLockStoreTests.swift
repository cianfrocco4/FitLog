//
//  UserDefaultsConsistencyLockStoreTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct UserDefaultsConsistencyLockStoreTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func crudRoundTripSurvivesReload() throws {
        let suite = "fitlog.tests.consistencyLock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar)
        let start = day(2026, 6, 10)
        let planned = day(2026, 6, 14)
        let window = try store.start(
            reason: .travel,
            plannedEndDate: planned,
            note: "  Family trip  ",
            now: start,
            calendar: calendar
        )
        #expect(window.reason == .travel)
        #expect(window.note == "Family trip")
        #expect(store.activeLock(asOf: start, calendar: calendar)?.id == window.id)

        let reloaded = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar)
        let loaded = try #require(reloaded.reload().first)
        #expect(loaded.id == window.id)
        #expect(loaded.reason == .travel)
        #expect(loaded.plannedEndDate == planned)

        let resumed = try reloaded.resume(now: day(2026, 6, 12, hour: 15), calendar: calendar)
        #expect(resumed.endedAt != nil)
        #expect(reloaded.activeLock(asOf: day(2026, 6, 12, hour: 16), calendar: calendar) == nil)
        #expect(UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar).loadAll().count == 1)

        try reloaded.delete(id: window.id)
        #expect(UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar).loadAll().isEmpty)
    }

    @Test func overlappingAndAdjacentWindowsMergeOnReplace() throws {
        let suite = "fitlog.tests.consistencyLock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar)
        try store.replaceAll([
            ConsistencyLockWindow(
                startDate: day(2026, 6, 1),
                plannedEndDate: day(2026, 6, 3),
                endedAt: day(2026, 6, 4),
                reason: .plannedBreak
            ),
            ConsistencyLockWindow(
                startDate: day(2026, 6, 4),
                plannedEndDate: day(2026, 6, 6),
                endedAt: day(2026, 6, 7),
                reason: .travel
            ),
            ConsistencyLockWindow(
                startDate: day(2026, 6, 5),
                plannedEndDate: day(2026, 6, 8),
                endedAt: day(2026, 6, 9),
                reason: .other
            )
        ])
        #expect(store.loadAll().count == 1)
        let merged = try #require(store.loadAll().first)
        #expect(merged.startDate == day(2026, 6, 1))
        #expect(merged.endedAt == day(2026, 6, 9))
    }

    @Test func earlyResumeClosesActiveWindow() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .plannedBreak,
            plannedEndDate: day(2026, 6, 20),
            note: nil,
            now: day(2026, 6, 10),
            calendar: calendar
        )
        let resumed = try store.resume(now: day(2026, 6, 12, hour: 9), calendar: calendar)
        #expect(resumed.endedAt == day(2026, 6, 12, hour: 9))
        #expect(store.activeLock(asOf: day(2026, 6, 12, hour: 10), calendar: calendar) == nil)
        #expect(store.loadAll().count == 1)
    }

    @Test func plannedEndDateExpiresAndKeepsHistory() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .injuryRecovery,
            plannedEndDate: day(2026, 6, 12),
            note: nil,
            now: day(2026, 6, 10),
            calendar: calendar
        )
        #expect(store.activeLock(asOf: day(2026, 6, 12, hour: 18), calendar: calendar) != nil)
        try store.expireElapsed(now: day(2026, 6, 13), calendar: calendar)
        #expect(store.activeLock(asOf: day(2026, 6, 13), calendar: calendar) == nil)
        let historical = try #require(store.loadAll().first)
        #expect(historical.endedAt == day(2026, 6, 13))
        #expect(historical.plannedEndDate == day(2026, 6, 12))
    }

    @Test func workoutLoggedDuringPauseAutoResumesWithoutKeepingWorkoutDayPaused() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .travel,
            plannedEndDate: day(2026, 6, 18),
            note: nil,
            now: day(2026, 6, 10),
            calendar: calendar
        )
        let resumed = try store.autoResumeIfWorkoutLogged(
            completedWorkoutDays: [day(2026, 6, 13)],
            now: day(2026, 6, 13, hour: 19),
            calendar: calendar
        )
        #expect(resumed?.endedAt == day(2026, 6, 13))
        #expect(store.activeLock(asOf: day(2026, 6, 13, hour: 20), calendar: calendar) == nil)

        let paused = ConsistencyLockCalendar.pausedDays(
            windows: store.loadAll(),
            asOf: day(2026, 6, 13, hour: 20),
            calendar: calendar
        )
        #expect(paused.contains(day(2026, 6, 10)))
        #expect(paused.contains(day(2026, 6, 12)))
        #expect(!paused.contains(day(2026, 6, 13)))
    }

    @Test func corruptPayloadReloadsEmpty() {
        let suite = "fitlog.tests.consistencyLock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("not-json".utf8), forKey: UserDefaultsConsistencyLockStore.storageKey)
        let store = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: calendar)
        #expect(store.reload().isEmpty)
        #expect(store.activeLock(asOf: Date(), calendar: calendar) == nil)
    }

    @Test func startWhileActiveThrows() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .other,
            plannedEndDate: nil,
            note: nil,
            now: day(2026, 6, 10),
            calendar: calendar
        )
        #expect(throws: ConsistencyLockStoreError.alreadyActive) {
            try store.start(
                reason: .travel,
                plannedEndDate: nil,
                note: nil,
                now: day(2026, 6, 11),
                calendar: calendar
            )
        }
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
