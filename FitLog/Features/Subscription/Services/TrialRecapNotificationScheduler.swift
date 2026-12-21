//
//  TrialRecapNotificationScheduler.swift
//  FitLog
//
//  Optional local Day-12 reminder. Schedules one honest notification while the
//  trial will renew, and clears it after cancel, conversion, or lost entitlement.
//  iOS can call `sync` without this module owning Home or Onboarding views.
//

import Foundation
import UserNotifications

enum TrialRecapNotificationCopy {
    static let title = "Your FitLog trial ends soon"

    /// Honest reminder used only when `willRenew == true`.
    static let renewingBody =
        "Your free trial ends in about 2 days. Premium renews unless you cancel in Settings. Monthly is $5.99 and annual is $49.99."

    static func body(willRenew: Bool) -> String? {
        willRenew ? renewingBody : nil
    }
}

protocol TrialRecapNotificationCentering: AnyObject {
    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws
    func clearTrialRecapNotifications(identifier: String)
    func hasDeliveredTrialRecap(identifier: String) async -> Bool
}

extension UNUserNotificationCenter: TrialRecapNotificationCentering {
    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws {
        try await add(request)
    }

    func clearTrialRecapNotifications(identifier: String) {
        removePendingNotificationRequests(withIdentifiers: [identifier])
        removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func hasDeliveredTrialRecap(identifier: String) async -> Bool {
        let delivered = await deliveredNotifications()
        return delivered.contains { $0.request.identifier == identifier }
    }
}

enum TrialRecapNotificationScheduler {
    static let identifier = "fitlog.trial.recap.day12"
    /// Used when the recap window is already open so the reminder still fires once.
    static let immediateDelaySeconds: TimeInterval = 1

    @MainActor
    private static var syncGeneration = 0
    @MainActor
    private static var syncTail: Task<Void, Never>?

    /// Builds a single local request. Returns `nil` unless the trial is active and will renew.
    static func makeRequest(
        details: PremiumAccessDetails,
        policy: RecapWindowPolicy,
        alreadyShown: Bool = false
    ) -> UNNotificationRequest? {
        guard details.isActive, details.isInTrialPeriod, !details.isPromotional else { return nil }
        guard details.willRenew else { return nil }
        guard !alreadyShown else { return nil }
        guard let expiration = details.trialExpirationDate ?? details.expirationDate else { return nil }
        guard expiration > policy.now else { return nil }
        guard let body = TrialRecapNotificationCopy.body(willRenew: details.willRenew) else { return nil }

        let fireDate = expiration.addingTimeInterval(-policy.maximumHoursRemaining * 3_600)
        let interval: TimeInterval
        if fireDate <= policy.now {
            interval = immediateDelaySeconds
        } else {
            interval = fireDate.timeIntervalSince(policy.now)
        }
        guard interval > 0 else { return nil }

        let content = UNMutableNotificationContent()
        content.title = TrialRecapNotificationCopy.title
        content.body = body
        content.sound = .default
        content.userInfo = [
            "kind": "trial_recap",
            "will_renew": "true"
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    /// True when a renewing, unexpired trial still needs the Day-12 reminder.
    static func shouldSchedule(
        details: PremiumAccessDetails,
        policy: RecapWindowPolicy,
        alreadyShown: Bool = false
    ) -> Bool {
        makeRequest(details: details, policy: policy, alreadyShown: alreadyShown) != nil
    }

    /// Schedules or clears the reminder from the current entitlement snapshot.
    /// Serialized so a later cancel/convert sync cannot lose to an earlier add.
    @MainActor
    static func sync(
        details: PremiumAccessDetails,
        productID: String = "subscription",
        policy: RecapWindowPolicy,
        alreadyShown: Bool = false,
        center: any TrialRecapNotificationCentering = UNUserNotificationCenter.current(),
        scheduleStore: TrialRecapNotificationScheduleStore = .shared
    ) async {
        syncGeneration += 1
        let generation = syncGeneration
        let previous = syncTail
        let task = Task { @MainActor in
            await previous?.value
            await performSync(
                details: details,
                productID: productID,
                policy: policy,
                alreadyShown: alreadyShown,
                center: center,
                scheduleStore: scheduleStore,
                generation: generation
            )
        }
        syncTail = task
        await task.value
    }

    @MainActor
    private static func performSync(
        details: PremiumAccessDetails,
        productID: String,
        policy: RecapWindowPolicy,
        alreadyShown: Bool,
        center: any TrialRecapNotificationCentering,
        scheduleStore: TrialRecapNotificationScheduleStore,
        generation: Int
    ) async {
        guard let request = makeRequest(details: details, policy: policy, alreadyShown: alreadyShown) else {
            await rememberDeliveryIfNeeded(center: center, scheduleStore: scheduleStore)
            center.clearTrialRecapNotifications(identifier: identifier)
            // Drop pending markers so a trial that never fired can schedule again.
            // Delivered tokens stay, so a temporary inactive snapshot cannot
            // cause the same trial reminder to fire twice.
            scheduleStore.clearAllScheduled()
            return
        }

        let expiration = details.trialExpirationDate ?? details.expirationDate
        if let expiration {
            let key = TrialRecapDedupeKey.make(productID: productID, expirationDate: expiration)
            if scheduleStore.hasDelivered(dedupeKey: key) {
                return
            }
            if scheduleStore.hasScheduled(dedupeKey: key) {
                // Already scheduled for this trial window. Leave it in place.
                return
            }
        }

        guard generation == syncGeneration else {
            // A newer sync is already queued and will apply the latest intent.
            return
        }
        do {
            try await center.addTrialRecapRequest(request)
        } catch {
            return
        }

        if generation != syncGeneration {
            // A newer sync superseded this add. Remove the stale request; the
            // serialized newer sync re-applies the latest entitlement intent.
            center.clearTrialRecapNotifications(identifier: identifier)
            return
        }

        if let expiration {
            scheduleStore.markScheduled(productID: productID, expirationDate: expiration)
        }
    }

    @MainActor
    private static func rememberDeliveryIfNeeded(
        center: any TrialRecapNotificationCentering,
        scheduleStore: TrialRecapNotificationScheduleStore
    ) async {
        guard await center.hasDeliveredTrialRecap(identifier: identifier) else { return }
        if let lastKey = scheduleStore.lastScheduledKey {
            scheduleStore.markDelivered(dedupeKey: lastKey)
        }
    }
}
