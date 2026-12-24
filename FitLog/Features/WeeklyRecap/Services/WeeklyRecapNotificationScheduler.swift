//
//  WeeklyRecapNotificationScheduler.swift
//  FitLog
//
//  Optional Sunday-evening local reminder. Schedules only when notifications
//  are already authorized. Never prompts and never uses remote push.
//

import Foundation
import UserNotifications

enum WeeklyRecapNotificationCopy {
    static let title = "Your weekly recap is ready"
    static let body = "Sessions, volume, PRs, and consistency from this week — on your phone."
}

protocol WeeklyRecapNotificationCentering: AnyObject {
    func addWeeklyRecapRequest(_ request: UNNotificationRequest) async throws
    func clearWeeklyRecapNotifications(identifier: String) async
    func weeklyRecapAuthorizationGranted() async -> Bool
}

extension UNUserNotificationCenter: WeeklyRecapNotificationCentering {
    func addWeeklyRecapRequest(_ request: UNNotificationRequest) async throws {
        try await add(request)
    }

    func clearWeeklyRecapNotifications(identifier: String) async {
        removePendingNotificationRequests(withIdentifiers: [identifier])
        removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func weeklyRecapAuthorizationGranted() async -> Bool {
        let settings = await notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied, .notDetermined:
            return false
        @unknown default:
            return false
        }
    }
}

enum WeeklyRecapNotificationScheduler {
    static let identifier = "fitlog.weekly.recap.sunday"

    static func makeRequest(
        now: Date,
        calendar: Calendar = .current,
        notificationsEnabled: Bool,
        dismissedForWeek: Bool
    ) -> UNNotificationRequest? {
        guard notificationsEnabled else { return nil }
        let fireDate = WeeklyRecapAvailability.nextSundayEvening(after: now, calendar: calendar)
        let weekKey = WeeklyRecapAvailability.weekKey(
            for: WeeklyRecapAvailability.recapWeekContaining(now: fireDate, calendar: calendar),
            calendar: calendar
        )
        if dismissedForWeek,
           WeeklyRecapAvailability.isInAvailabilityWindow(now: now, calendar: calendar),
           WeeklyRecapAvailability.weekKey(
            for: WeeklyRecapAvailability.recapWeekContaining(now: now, calendar: calendar),
            calendar: calendar
           ) == weekKey {
            return nil
        }

        let interval = fireDate.timeIntervalSince(now)
        guard interval > 0 else { return nil }

        let content = UNMutableNotificationContent()
        content.title = WeeklyRecapNotificationCopy.title
        content.body = WeeklyRecapNotificationCopy.body
        content.sound = .default
        content.userInfo = [
            "kind": "weekly_recap",
            "week_key": weekKey
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    static func cancel(
        center: (any WeeklyRecapNotificationCentering)? = nil
    ) async {
        let center = center ?? UNUserNotificationCenter.current()
        await center.clearWeeklyRecapNotifications(identifier: identifier)
    }

    @MainActor
    static func sync(
        now: Date = Date(),
        calendar: Calendar = .current,
        store: any WeeklyRecapStoring = UserDefaultsWeeklyRecapStore(),
        center: (any WeeklyRecapNotificationCentering)? = nil
    ) async {
        let center = center ?? UNUserNotificationCenter.current()
        let authorized = await center.weeklyRecapAuthorizationGranted()
        guard authorized else {
            await center.clearWeeklyRecapNotifications(identifier: identifier)
            return
        }

        let recapDate = WeeklyRecapAvailability.recapWeekContaining(now: now, calendar: calendar)
        let weekKey = WeeklyRecapAvailability.weekKey(for: recapDate, calendar: calendar)
        let dismissed = store.isDismissed(weekKey: weekKey)

        guard let request = makeRequest(
            now: now,
            calendar: calendar,
            notificationsEnabled: true,
            dismissedForWeek: dismissed
        ) else {
            await center.clearWeeklyRecapNotifications(identifier: identifier)
            return
        }

        await center.clearWeeklyRecapNotifications(identifier: identifier)
        try? await center.addWeeklyRecapRequest(request)
    }
}
