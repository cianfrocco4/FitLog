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

@MainActor
protocol TrialRecapNotificationCentering: AnyObject {
    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws
    func clearTrialRecapNotifications(identifier: String)
    func deliveredTrialRecapKey(identifier: String) async -> String?
    func hasPendingTrialRecap(identifier: String) async -> Bool
}

extension UNUserNotificationCenter: @MainActor TrialRecapNotificationCentering {
    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws {
        try await add(request)
    }

    func clearTrialRecapNotifications(identifier: String) {
        removePendingNotificationRequests(withIdentifiers: [identifier])
        removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func deliveredTrialRecapKey(identifier: String) async -> String? {
        let delivered = await deliveredNotifications()
        guard let match = delivered.first(where: { $0.request.identifier == identifier }) else {
            return nil
        }
        return match.request.content.userInfo["trial_key"] as? String
    }

    func hasPendingTrialRecap(identifier: String) async -> Bool {
        let pending = await pendingNotificationRequests()
        return pending.contains { $0.identifier == identifier }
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
        alreadyShown: Bool = false,
        trialKey: String? = nil
    ) -> UNNotificationRequest? {
        guard details.isActive, details.isInTrialPeriod, !details.isPromotional else { return nil }
        guard details.willRenew else { return nil }
        guard !alreadyShown else { return nil }
        guard let expiration = details.trialExpirationDate ?? details.expirationDate else { return nil }
        guard expiration > policy.now else { return nil }
        guard let body = TrialRecapNotificationCopy.body(willRenew: details.willRenew) else { return nil }

        let fireDate = scheduledFireDate(expiration: expiration, policy: policy)
        let interval = fireDate.timeIntervalSince(policy.now)
        guard interval > 0 else { return nil }

        let content = UNMutableNotificationContent()
        content.title = TrialRecapNotificationCopy.title
        content.body = body
        content.sound = .default
        var userInfo: [String: String] = [
            "kind": "trial_recap",
            "will_renew": "true"
        ]
        if let trialKey {
            userInfo["trial_key"] = trialKey
        }
        content.userInfo = userInfo

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    static func scheduledFireDate(expiration: Date, policy: RecapWindowPolicy) -> Date {
        let fireDate = expiration.addingTimeInterval(-policy.maximumHoursRemaining * 3_600)
        if fireDate <= policy.now {
            return policy.now.addingTimeInterval(immediateDelaySeconds)
        }
        return fireDate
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
    /// Calls run one at a time so an older snapshot cannot clear or replace a
    /// reminder that a later `sync` already applied.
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
        await reconcileDelivery(center: center, scheduleStore: scheduleStore)

        let expiration = details.trialExpirationDate ?? details.expirationDate
        let trialKey = expiration.map {
            TrialRecapDedupeKey.make(productID: productID, expirationDate: $0)
        }

        guard let request = makeRequest(
            details: details,
            policy: policy,
            alreadyShown: alreadyShown,
            trialKey: trialKey
        ) else {
            // A newer sync already owns the center. Do not clear its reminder.
            guard generation == syncGeneration else { return }
            center.clearTrialRecapNotifications(identifier: identifier)
            // Drop pending markers so a trial that never fired can schedule again.
            // Delivered tokens stay, so a dismissed reminder cannot fire twice.
            scheduleStore.clearAllScheduled()
            return
        }

        if let trialKey {
            if scheduleStore.hasDelivered(dedupeKey: trialKey) {
                return
            }
            if scheduleStore.hasScheduled(dedupeKey: trialKey),
               await center.hasPendingTrialRecap(identifier: identifier) {
                return
            }
        }

        guard generation == syncGeneration else { return }
        // A new trial window must not inherit an older delivered banner.
        center.clearTrialRecapNotifications(identifier: identifier)
        do {
            try await center.addTrialRecapRequest(request)
        } catch {
            return
        }

        if generation != syncGeneration {
            // Leave the center alone. The newer sync queued behind this one
            // applies the latest snapshot, including a fresh schedule.
            return
        }

        if let expiration, let trialKey {
            scheduleStore.markScheduled(
                dedupeKey: trialKey,
                fireDate: scheduledFireDate(expiration: expiration, policy: policy)
            )
        }
    }

    @MainActor
    private static func reconcileDelivery(
        center: any TrialRecapNotificationCentering,
        scheduleStore: TrialRecapNotificationScheduleStore
    ) async {
        if let deliveredKey = await center.deliveredTrialRecapKey(identifier: identifier) {
            scheduleStore.markDelivered(dedupeKey: deliveredKey)
        }
    }
}
