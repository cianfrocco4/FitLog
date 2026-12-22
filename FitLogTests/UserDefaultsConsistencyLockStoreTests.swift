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
                reason: .plannedBreak,
                calendar: calendar
            ),
            ConsistencyLockWindow(
                startDate: day(2026, 6, 4),
                plannedEndDate: day(2026, 6, 6),
                endedAt: day(2026, 6, 7),
                reason: .travel,
                calendar: calendar
            ),
            ConsistencyLockWindow(
                startDate: day(2026, 6, 5),
                plannedEndDate: day(2026, 6, 8),
                endedAt: day(2026, 6, 9),
                reason: .other,
                calendar: calendar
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
            completedWorkouts: [day(2026, 6, 13, hour: 18)],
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

    @Test func sameDayWorkoutBeforeLockDoesNotAutoResume() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .travel,
            plannedEndDate: day(2026, 6, 18),
            note: nil,
            now: day(2026, 6, 10, hour: 15),
            calendar: calendar
        )
        let resumed = try store.autoResumeIfWorkoutLogged(
            completedWorkouts: [day(2026, 6, 10, hour: 8)],
            now: day(2026, 6, 10, hour: 16),
            calendar: calendar
        )
        #expect(resumed == nil)
        #expect(store.activeLock(asOf: day(2026, 6, 10, hour: 16), calendar: calendar) != nil)

        let later = try store.autoResumeIfWorkoutLogged(
            completedWorkouts: [day(2026, 6, 10, hour: 8), day(2026, 6, 10, hour: 18)],
            now: day(2026, 6, 10, hour: 19),
            calendar: calendar
        )
        #expect(later?.endedAt == day(2026, 6, 10))
    }

    @Test func dayKeysSurviveTimeZoneChange() throws {
        let suite = "fitlog.tests.consistencyLock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!

        let tokyoStore = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: tokyo)
        let started = tokyo.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 9))!
        let planned = tokyo.date(from: DateComponents(year: 2026, month: 6, day: 14))!
        _ = try tokyoStore.start(
            reason: .travel,
            plannedEndDate: planned,
            note: nil,
            now: started,
            calendar: tokyo
        )

        let pacificStore = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: pacific)
        let loaded = try #require(pacificStore.loadAll().first)
        #expect(loaded.startDayKey == "2026-06-10")
        #expect(loaded.plannedEndDayKey == "2026-06-14")
        #expect(pacificStore.activeLock(asOf: pacific.date(from: DateComponents(year: 2026, month: 6, day: 14, hour: 20))!, calendar: pacific) != nil)

        try pacificStore.expireElapsed(
            now: pacific.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 1))!,
            calendar: pacific
        )
        #expect(pacificStore.activeLock(asOf: pacific.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 2))!, calendar: pacific) == nil)
        let paused = ConsistencyLockCalendar.pausedDays(
            windows: pacificStore.loadAll(),
            asOf: pacific.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 2))!,
            calendar: pacific
        )
        #expect(paused.contains(ConsistencyLockCalendar.date(fromDayKey: "2026-06-10", calendar: pacific)!))
        #expect(paused.contains(ConsistencyLockCalendar.date(fromDayKey: "2026-06-14", calendar: pacific)!))
        #expect(!paused.contains(ConsistencyLockCalendar.date(fromDayKey: "2026-06-15", calendar: pacific)!))
    }

    @Test func backupRestorePreservesDayKeysAcrossTimeZones() throws {
        let suite = "fitlog.tests.consistencyLock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!

        let tokyoStore = UserDefaultsConsistencyLockStore(defaults: defaults, calendar: tokyo)
        _ = try tokyoStore.start(
            reason: .travel,
            plannedEndDate: tokyo.date(from: DateComponents(year: 2026, month: 6, day: 14))!,
            note: nil,
            now: tokyo.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 9))!,
            calendar: tokyo
        )
        let backup = tokyoStore.loadEnvelope()

        let pacificDefaults = UserDefaults(suiteName: "\(suite).pacific")!
        defer { pacificDefaults.removePersistentDomain(forName: "\(suite).pacific") }
        let pacificStore = UserDefaultsConsistencyLockStore(defaults: pacificDefaults, calendar: pacific)
        try pacificStore.saveEnvelope(backup)

        let restored = try #require(pacificStore.loadAll().first)
        #expect(restored.startDayKey == "2026-06-10")
        #expect(restored.plannedEndDayKey == "2026-06-14")
        #expect(pacificStore.activeLock(
            asOf: pacific.date(from: DateComponents(year: 2026, month: 6, day: 14, hour: 20))!,
            calendar: pacific
        ) != nil)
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
