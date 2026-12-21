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
        let center = RecordingTrialRecapNotificationCenter()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let renewing = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: true)
        await TrialRecapNotificationScheduler.sync(
            details: renewing,
            policy: .standard(now: now),
            center: center
        )
        #expect(center.added.count == 1)
        #expect(center.cleared == [TrialRecapNotificationScheduler.identifier])

        let cancelled = trialDetails(expiration: now.addingTimeInterval(5 * 24 * 3_600), willRenew: false)
        await TrialRecapNotificationScheduler.sync(
            details: cancelled,
            policy: .standard(now: now),
            center: center
        )
        #expect(center.added.count == 1)
        #expect(center.cleared.count == 2)

        await TrialRecapNotificationScheduler.sync(
            details: .inactive,
            policy: .standard(now: now),
            center: center
        )
        #expect(center.added.count == 1)
        #expect(center.cleared.count == 3)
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
}

@MainActor
private final class RecordingTrialRecapNotificationCenter: TrialRecapNotificationCentering {
    private(set) var added: [UNNotificationRequest] = []
    private(set) var cleared: [String] = []

    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws {
        added.append(request)
    }

    func clearTrialRecapNotifications(identifier: String) {
        cleared.append(identifier)
    }
}
