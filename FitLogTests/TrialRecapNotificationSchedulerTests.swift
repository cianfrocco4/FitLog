//
//  TrialRecapNotificationSchedulerTests.swift
//  FitLogTests
//

import Foundation
import Testing
import UserNotifications
@testable import FitLog

@Suite(.serialized)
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
        #expect(await harness.center.addedCount == 1)
        #expect(await harness.center.isPending)

        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)
        await TrialRecapNotificationScheduler.sync(
            details: cancelled,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 1)
        #expect(await harness.center.isPending == false)
        #expect(await harness.center.clearedIdentifiers.contains(TrialRecapNotificationScheduler.identifier))

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 1)
        #expect(await harness.center.isPending == false)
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
        #expect(await harness.center.addedCount == 2)
        #expect(await harness.center.isPending)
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
        #expect(await harness.center.isPending == false)
        #expect(!harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: trialExpiration))

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 2)
        #expect(await harness.center.isPending)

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
        #expect(await harness.center.addedCount == 3)
        #expect(await harness.center.isPending)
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
        #expect(await harness.center.addedCount == 1)
        await harness.center.markDelivered()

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
        #expect(await harness.center.addedCount == 1)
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
        await harness.center.markDelivered()
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(2)),
            center: harness.center,
            scheduleStore: harness.store
        )
        await harness.center.dismissDelivered()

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
        #expect(await harness.center.addedCount == 1)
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
        #expect(await harness.center.addedCount == 1)
        await harness.center.removePendingWithoutDelivery()

        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 2)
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
        await harness.center.markDelivered()

        await TrialRecapNotificationScheduler.sync(
            details: secondTrial,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .sandboxQA(now: now),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 2)
        #expect(await harness.center.isPending)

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
        #expect(await harness.center.addedCount == 3)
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
        #expect(await harness.center.addedCount == 1)
        #expect(harness.store.hasScheduled(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration))
        // Scheduling clears any older banner first, so later syncs must not add another clear.
        let clearsAfterSchedule = await harness.center.clearedIdentifiers.count

        await harness.center.markDelivered()
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now.addingTimeInterval(5)),
            center: harness.center,
            scheduleStore: harness.store
        )
        #expect(await harness.center.addedCount == 1)
        #expect(await harness.center.isDelivered)
        #expect(await harness.center.clearedIdentifiers.count == clearsAfterSchedule)
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_staleRenewingAddCannotSurviveALaterCancellation() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        await harness.center.setDelayAdds(true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)
        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)

        // Park sync #1 in add, enqueue sync #2 without awaiting it, then release #1.
        // Awaiting #2 before the release deadlocks because #2 waits on #1's queue.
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
        await harness.center.releaseAdds()
        await first.value
        await second.value

        #expect(await harness.center.isPending == false)
        #expect(await harness.center.addedCount == 1)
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
        #expect(await scheduled.center.isPending)

        await scheduled.center.setDelayLookups(true)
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
        await scheduled.center.releaseLookups()
        await cancellation.value

        #expect(await scheduled.center.isPending == false)
        #expect(await other.center.isPending)
    }

    @Test(.timeLimit(.minutes(1)))
    func sync_staleCancellationCannotClearANewerRenewingReminder() async {
        let harness = makeHarness()
        defer { harness.destroy() }
        await harness.center.setDelayLookups(true)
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
        await harness.center.releaseLookups()
        await first.value
        await second.value

        #expect(await harness.center.isPending)
        #expect(await harness.center.addedCount == 1)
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
        await harness.center.setDelayAdds(true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)

        // Same order as the cancellation race: never await sync #2 while sync #1 is parked.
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
        await harness.center.releaseAdds()
        await first.value
        await second.value

        #expect(await harness.center.isPending)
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

private actor RecordingTrialRecapNotificationCenter: TrialRecapNotificationCentering {
    private var added: [UNNotificationRequest] = []
    private var cleared: [String] = []
    private var pending = false
    private var delivered = false
    private var delayAdds = false
    private var delayLookups = false

    private var addStarted = false
    private var addReleased = false
    private var lookupStarted = false
    private var lookupsReleased = false
    private var addContinuation: CheckedContinuation<Void, Never>?
    private var lookupContinuation: CheckedContinuation<Void, Never>?
    private var addStartWaiters: [CheckedContinuation<Bool, Never>] = []
    private var lookupStartWaiters: [CheckedContinuation<Bool, Never>] = []

    var addedCount: Int { added.count }
    var isPending: Bool { pending }
    var isDelivered: Bool { delivered }
    var clearedIdentifiers: [String] { cleared }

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
        resumeAddStartWaiters(started: true)
        if delayAdds, !addReleased {
            await withCheckedContinuation { continuation in
                if addReleased {
                    continuation.resume()
                } else {
                    addContinuation = continuation
                    scheduleAddTimeout()
                }
            }
        }
        added.append(request)
        pending = true
        delivered = false
    }

    func clearTrialRecapNotifications(identifier: String) async {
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

    func setDelayAdds(_ delay: Bool) {
        delayAdds = delay
    }

    func setDelayLookups(_ delay: Bool) {
        delayLookups = delay
    }

    func waitUntilAddStarted() async -> Bool {
        if addStarted { return true }
        return await withCheckedContinuation { continuation in
            addStartWaiters.append(continuation)
            scheduleAddStartTimeout()
        }
    }

    func releaseAdds() {
        addReleased = true
        delayAdds = false
        addContinuation?.resume()
        addContinuation = nil
    }

    func waitUntilLookupStarted() async -> Bool {
        if lookupStarted { return true }
        return await withCheckedContinuation { continuation in
            lookupStartWaiters.append(continuation)
            scheduleLookupStartTimeout()
        }
    }

    func releaseLookups() {
        lookupsReleased = true
        delayLookups = false
        lookupContinuation?.resume()
        lookupContinuation = nil
    }

    private func waitIfLookupsAreDelayed() async {
        lookupStarted = true
        resumeLookupStartWaiters(started: true)
        if delayLookups, !lookupsReleased {
            await withCheckedContinuation { continuation in
                if lookupsReleased {
                    continuation.resume()
                } else {
                    lookupContinuation = continuation
                    scheduleLookupTimeout()
                }
            }
        }
    }

    private func scheduleAddTimeout() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            await self.releaseAdds()
        }
    }

    private func scheduleLookupTimeout() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            await self.releaseLookups()
        }
    }

    private func scheduleAddStartTimeout() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            await self.resumeAddStartWaiters(started: false)
        }
    }

    private func scheduleLookupStartTimeout() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            await self.resumeLookupStartWaiters(started: false)
        }
    }

    private func resumeAddStartWaiters(started: Bool) {
        let waiters = addStartWaiters
        addStartWaiters.removeAll()
        for waiter in waiters {
            waiter.resume(returning: started || addStarted)
        }
    }

    private func resumeLookupStartWaiters(started: Bool) {
        let waiters = lookupStartWaiters
        lookupStartWaiters.removeAll()
        for waiter in waiters {
            waiter.resume(returning: started || lookupStarted)
        }
    }
}
