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
        _ = now
        _ = dismissedForWeek
        guard notificationsEnabled else { return nil }

        let content = UNMutableNotificationContent()
        content.title = WeeklyRecapNotificationCopy.title
        content.body = WeeklyRecapNotificationCopy.body
        content.sound = .default
        content.userInfo = [
            "kind": "weekly_recap"
        ]

        var components = DateComponents()
        components.calendar = WeeklyRecapAvailability.isoCalendar(from: calendar)
        components.timeZone = calendar.timeZone
        components.weekday = 1
        components.hour = WeeklyRecapAvailability.sundayEveningHour
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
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
        _ = store
        let center = center ?? UNUserNotificationCenter.current()
        let authorized = await center.weeklyRecapAuthorizationGranted()
        guard authorized else {
            await center.clearWeeklyRecapNotifications(identifier: identifier)
            return
        }

        guard let request = makeRequest(
            now: now,
            calendar: calendar,
            notificationsEnabled: true,
            dismissedForWeek: false
        ) else {
            await center.clearWeeklyRecapNotifications(identifier: identifier)
            return
        }

        await center.clearWeeklyRecapNotifications(identifier: identifier)
        try? await center.addWeeklyRecapRequest(request)
    }
}
