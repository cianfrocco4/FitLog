//
//  TrialRecapNotificationSchedulerTests.swift
//  FitLogTests
//

import Foundation
import Testing
import UserNotifications
@testable import FitLog

@Suite
@MainActor
struct TrialRecapNotificationSchedulerTests {

    @Test func makeRequest_schedulesHonestReminderForRenewingTrial() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = now.addingTimeInterval(5 * 24 * 3_600)
        let details = trialDetails(expiration: expiration, willRenew: true)
        let request = try #require(
            TrialRecapNotificationScheduler.makeRequest(
                details: details,
                policy: .standard(now: now)
            )
        )
        #expect(request.identifier == TrialRecapNotificationScheduler.identifier)
        #expect(request.content.title == TrialRecapNotificationCopy.title)
        #expect(request.content.body == TrialRecapNotificationCopy.renewingBody)
        #expect(request.content.body.contains("$5.99"))
        #expect(request.content.body.contains("$49.99"))
        #expect(!request.content.body.localizedCaseInsensitiveContains("lifetime"))
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(trigger.timeInterval == 3 * 24 * 3_600)
        #expect(trigger.repeats == false)
    }

    @Test func makeRequest_usesImmediateDelayInsideTheWindow() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = now.addingTimeInterval(12 * 3_600)
        let request = try #require(
            TrialRecapNotificationScheduler.makeRequest(
                details: trialDetails(expiration: expiration, willRenew: true),
                policy: .standard(now: now)
            )
        )
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(trigger.timeInterval == TrialRecapNotificationScheduler.immediateDelaySeconds)
    }

    @Test func makeRequest_returnsNilWhenTrialWillNotRenew() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let details = trialDetails(expiration: now.addingTimeInterval(24 * 3_600), willRenew: false)
        #expect(
            TrialRecapNotificationScheduler.makeRequest(
                details: details,
                policy: .standard(now: now)
            ) == nil
        )
        #expect(TrialRecapNotificationCopy.body(willRenew: false) == nil)
        #expect(!TrialRecapNotificationScheduler.shouldSchedule(details: details, policy: .standard(now: now)))
    }

    @Test func makeRequest_returnsNilAfterConversionExpiryOrAlreadyShown() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let paid = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: now.addingTimeInterval(20 * 24 * 3_600),
            isPromotional: false,
            periodTypeIsTrial: false
        )
        #expect(TrialRecapNotificationScheduler.makeRequest(details: paid, policy: .standard(now: now)) == nil)
        #expect(TrialRecapNotificationScheduler.makeRequest(details: .inactive, policy: .standard(now: now)) == nil)

        let expired = trialDetails(expiration: now.addingTimeInterval(-60), willRenew: true)
        #expect(TrialRecapNotificationScheduler.makeRequest(details: expired, policy: .standard(now: now)) == nil)

        let active = trialDetails(expiration: now.addingTimeInterval(24 * 3_600), willRenew: true)
        #expect(
            TrialRecapNotificationScheduler.makeRequest(
                details: active,
                policy: .standard(now: now),
                alreadyShown: true
            ) == nil
        )
    }

    @Test func sync_clearsPendingReminderWhenUserCancelsOrConverts() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        #expect(harness.center.pending)

        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)
        await TrialRecapNotificationScheduler.sync(
            details: cancelled,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        #expect(!harness.center.pending)
        #expect(harness.center.cleared.contains(TrialRecapNotificationScheduler.identifier))

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        #expect(!harness.center.pending)
        #expect(
            !harness.store.hasScheduled(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: now.addingTimeInterval(5 * 24 * 3_600)
            )
        )

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 2)
        #expect(harness.center.pending)
    }

    @Test func sync_clearsScheduleMarkerWhenInactiveOrConvertedExpirationDiffers() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let trialExpiration = now.addingTimeInterval(5 * 24 * 3_600)
        let renewing = trialDetails(expiration: trialExpiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: trialExpiration))

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(!harness.center.pending)
        #expect(!harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: trialExpiration))

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 2)
        #expect(harness.center.pending)

        let paid = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: now.addingTimeInterval(35 * 24 * 3_600),
            isPromotional: false,
            periodTypeIsTrial: false
        )
        await TrialRecapNotificationScheduler.sync(
            details: paid,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(!harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: trialExpiration))

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 3)
        #expect(harness.center.pending)
    }

    @Test func sync_doesNotRefireADeliveredReminderAfterATemporaryInactiveSnapshot() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let trialExpiration = now.addingTimeInterval(12 * 3_600)
        let renewing = trialDetails(expiration: trialExpiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        harness.center.markDelivered()

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(
            harness.store.hasDelivered(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: trialExpiration
            )
        )

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
    }

    @Test func sync_doesNotRefireADismissedReminderAfterItsFireDate() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let trialExpiration = now.addingTimeInterval(12 * 3_600)
        let renewing = trialDetails(expiration: trialExpiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        harness.center.markDelivered()
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(2)),
            center: harness.center,
            scheduleStore: harness.store
        )
        harness.center.dismissDelivered()

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(
            harness.store.hasDelivered(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: trialExpiration
            )
        )

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(6)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
    }

    @Test func sync_reschedulesWhenTheReminderNeverFired() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let trialExpiration = now.addingTimeInterval(12 * 3_600)
        let renewing = trialDetails(expiration: trialExpiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        harness.center.removePendingWithoutDelivery()

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 2)
        #expect(
            !harness.store.hasDelivered(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: trialExpiration
            )
        )
    }

    @Test func sync_olderDeliveryDoesNotSuppressALaterTrialReminder() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let firstExpiration = now.addingTimeInterval(12 * 3_600)
        let secondExpiration = now.addingTimeInterval(36 * 3_600)
        let firstTrial = trialDetails(expiration: firstExpiration, willRenew: true)
        let secondTrial = trialDetails(expiration: secondExpiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: firstTrial,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        harness.center.markDelivered()

        await TrialRecapNotificationScheduler.sync(
            details: secondTrial,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .sandboxQA(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 2)
        #expect(harness.center.pending)

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .sandboxQA(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(
            !harness.store.hasDelivered(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: secondExpiration
            )
        )

        await TrialRecapNotificationScheduler.sync(
            details: secondTrial,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .sandboxQA(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 3)
    }

    @Test func sync_doesNotRescheduleAfterTheReminderWasAlreadyScheduled() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = now.addingTimeInterval(12 * 3_600)
        let renewing = trialDetails(expiration: expiration, willRenew: true)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        #expect(harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration))

        harness.center.markDelivered()
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(harness.center.added.count == 1)
        #expect(harness.center.delivered)
        #expect(harness.center.cleared.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_staleRenewingAddCannotSurviveALaterCancellation() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.center.delayAdds = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)
        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)

        let first = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: renewing,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        let started = await harness.center.waitUntilAddStarted()
        #expect(started)

        let second = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: cancelled,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        harness.center.releaseAdds()
        await first.value
        await second.value

        #expect(!harness.center.pending)
        #expect(harness.center.added.count == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_otherCenterCannotSkipCancellationCleanup() async {
        let scheduled = makeHarness()
        let other = makeHarness()
        defer {
            scheduled.destroy()
            other.destroy()
        }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)
        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: scheduled.center,
            scheduleStore: scheduled.store
        )
        #expect(scheduled.center.pending)

        scheduled.center.delayLookups = true
        let cancellation = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: cancelled,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: scheduled.center,
                scheduleStore: scheduled.store
            )
        }
        let started = await scheduled.center.waitUntilLookupStarted()
        #expect(started)

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: other.center,
            scheduleStore: other.store
        )
        scheduled.center.releaseLookups()
        await cancellation.value

        #expect(!scheduled.center.pending)
        #expect(other.center.pending)
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_staleCancellationCannotClearANewerRenewingReminder() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.center.delayLookups = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)

        let first = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: cancelled,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        let started = await harness.center.waitUntilLookupStarted()
        #expect(started)

        let second = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: renewing,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        harness.center.releaseLookups()
        await first.value
        await second.value

        #expect(harness.center.pending)
        #expect(harness.center.added.count == 1)
        #expect(
            harness.store.hasScheduled(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: now.addingTimeInterval(5 * 24 * 3_600)
            )
        )
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_olderRenewingAddCannotClearANewerSchedule() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.center.delayAdds = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)

        let first = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: renewing,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        let started = await harness.center.waitUntilAddStarted()
        #expect(started)

        let second = Task { @MainActor in
            await TrialRecapNotificationScheduler.sync(
                details: renewing,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                center: harness.center,
                scheduleStore: harness.store
            )
        }
        harness.center.releaseAdds()
        await first.value
        await second.value

        #expect(harness.center.pending)
        #expect(
            harness.store.hasScheduled(
                productID: RevenueCatConfig.monthlyProductID,
                expirationDate: now.addingTimeInterval(5 * 24 * 3_600)
            )
        )
    }

    private func trialDetails(expiration: Date, willRenew: Bool) -> PremiumAccessDetails {
        PremiumAccessDetails.make(
            isActive: true,
            willRenew: willRenew,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: true
        )
    }

    private func makeHarness() -> Harness {
        let suite = "fitlog.tests.recapNotify.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return Harness(
            suiteName: suite,
            defaults: defaults,
            store: TrialRecapNotificationScheduleStore(defaults: defaults),
            center: RecordingTrialRecapNotificationCenter()
        )
    }

    private struct Harness {
        var suiteName: String
        var defaults: UserDefaults
        var store: TrialRecapNotificationScheduleStore
        var center: RecordingTrialRecapNotificationCenter

        func destroy() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }
}

@MainActor
private final class RecordingTrialRecapNotificationCenter: TrialRecapNotificationCentering {
    private(set) var added: [UNNotificationRequest] = []
    private(set) var cleared: [String] = []
    private(set) var pending = false
    private(set) var delivered = false
    var delayAdds = false
    var delayLookups = false

    private var addStarted = false
    private var addReleased = false
    private var lookupStarted = false
    private var lookupsReleased = false

    func deliveredTrialRecapKey(identifier: String) async -> String? {
        await waitIfLookupsAreDelayed()
        guard delivered, identifier == TrialRecapNotificationScheduler.identifier else { return nil }
        return added.last?.content.userInfo["trial_key"] as? String
    }

    func hasPendingTrialRecap(identifier: String) async -> Bool {
        pending && identifier == TrialRecapNotificationScheduler.identifier
    }

    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws {
        addStarted = true
        let deadline = Date().addingTimeInterval(2)
        while delayAdds, !addReleased, Date() < deadline {
            await Task.yield()
        }
        added.append(request)
        pending = true
        delivered = false
    }

    func clearTrialRecapNotifications(identifier: String) {
        cleared.append(identifier)
        pending = false
        delivered = false
    }

    func markDelivered() {
        pending = false
        delivered = true
    }

    func dismissDelivered() {
        delivered = false
    }

    func removePendingWithoutDelivery() {
        pending = false
        delivered = false
    }

    func waitUntilAddStarted(timeoutSeconds: TimeInterval = 2) async -> Bool {
        if addStarted { return true }
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while !addStarted, Date() < deadline {
            await Task.yield()
        }
        return addStarted
    }

    func releaseAdds() {
        addReleased = true
        delayAdds = false
    }

    func waitUntilLookupStarted(timeoutSeconds: TimeInterval = 2) async -> Bool {
        if lookupStarted { return true }
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while !lookupStarted, Date() < deadline {
            await Task.yield()
        }
        return lookupStarted
    }

    func releaseLookups() {
        lookupsReleased = true
        delayLookups = false
    }

    private func waitIfLookupsAreDelayed() async {
        lookupStarted = true
        let deadline = Date().addingTimeInterval(2)
        while delayLookups, !lookupsReleased, Date() < deadline {
            await Task.yield()
        }
    }
}
