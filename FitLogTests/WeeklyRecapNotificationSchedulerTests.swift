//
//  WeeklyRecapNotificationSchedulerTests.swift
//  FitLogTests
//

import Foundation
import Testing
import UserNotifications
@testable import FitLog

@Suite(.serialized)
@MainActor
struct WeeklyRecapNotificationSchedulerTests {
    @Test func makeRequest_returnsNilWhenNotificationsAreOff() {
        let now = date(2026, 12, 24, 15)
        #expect(
            WeeklyRecapNotificationScheduler.makeRequest(
                now: now,
                calendar: utc,
                notificationsEnabled: false,
                dismissedForWeek: false
            ) == nil
        )
    }

    @Test func makeRequest_schedulesSundayEveningWhenAuthorized() throws {
        let now = date(2026, 12, 24, 15)
        let request = try #require(
            WeeklyRecapNotificationScheduler.makeRequest(
                now: now,
                calendar: utc,
                notificationsEnabled: true,
                dismissedForWeek: false
            )
        )
        #expect(request.identifier == WeeklyRecapNotificationScheduler.identifier)
        #expect(request.content.title == WeeklyRecapNotificationCopy.title)
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.weekday == 1)
        #expect(trigger.dateComponents.hour == WeeklyRecapAvailability.sundayEveningHour)
    }

    @Test func sync_clearsWhenAuthorizationIsMissing() async {
        let center = FakeWeeklyRecapCenter(authorized: false)
        await WeeklyRecapNotificationScheduler.sync(
            now: date(2026, 12, 24, 15),
            calendar: utc,
            store: UserDefaultsWeeklyRecapStore(defaults: isolatedDefaults()),
            center: center
        )
        #expect(center.clearedIdentifiers.contains(WeeklyRecapNotificationScheduler.identifier))
        #expect(center.addedRequests.isEmpty)
    }

    @Test func sync_schedulesWhenAlreadyAuthorized() async {
        let center = FakeWeeklyRecapCenter(authorized: true)
        await WeeklyRecapNotificationScheduler.sync(
            now: date(2026, 12, 24, 15),
            calendar: utc,
            store: UserDefaultsWeeklyRecapStore(defaults: isolatedDefaults()),
            center: center
        )
        #expect(center.addedRequests.count == 1)
        #expect(center.addedRequests.first?.identifier == WeeklyRecapNotificationScheduler.identifier)
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func isolatedDefaults() -> UserDefaults {
        UserDefaults(suiteName: "fitlog.weeklyRecap.notification.\(UUID().uuidString)")!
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

private final class FakeWeeklyRecapCenter: WeeklyRecapNotificationCentering {
    var authorized: Bool
    var addedRequests: [UNNotificationRequest] = []
    var clearedIdentifiers: [String] = []

    init(authorized: Bool) {
        self.authorized = authorized
    }

    func addWeeklyRecapRequest(_ request: UNNotificationRequest) async throws {
        addedRequests.append(request)
    }

    func clearWeeklyRecapNotifications(identifier: String) async {
        clearedIdentifiers.append(identifier)
        addedRequests.removeAll { $0.identifier == identifier }
    }

    func weeklyRecapAuthorizationGranted() async -> Bool {
        authorized
    }
}
