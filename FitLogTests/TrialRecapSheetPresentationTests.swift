//
//  TrialRecapSheetPresentationTests.swift
//  FitLogTests
//
//  Day-12 recap presentation, including cancelled trials that must not mention a charge.
//

import Foundation
import Testing
import UserNotifications
@testable import FitLog

@Suite
struct TrialRecapSheetPresentationTests {

    @Test func renewingRecap_mayMentionUpcomingCharge() {
        let recap = presentation(willRenew: true)
        let model = TrialRecapSheetPresentation.model(recap: recap, summary: sampleSummary())
        #expect(recap.mayMentionUpcomingCharge)
        #expect(model.mayMentionUpcomingCharge)
        #expect(model.primaryTitle == TrialRecapSheetPresentation.keepPremium)
        #expect(model.primaryAction == .keepPremium)
        #expect(model.body == "Premium renews unless you cancel.")
        #expect(!model.body.contains("$5.99"))
        #expect(!model.body.contains("$49.99"))
        #expect(model.userFacingLines.contains { TrialRecapSheetPresentation.mentionsUpcomingChargeOrRenewal($0) })
        #expect(model.stats.map(\.title) == ["Workouts", "Sets", "Volume", "Personal records"])
        #expect(model.stats.map(\.value) == ["4", "62", "18420 lb·rep", "3"])
        #expect(model.emptyProgress == nil)
        #expect(model.topLifts.first?.exerciseName == "Bench Press")
    }

    @Test func cancelledRecap_neverMentionsUpcomingChargeOrRenewal() {
        let recap = presentation(willRenew: false)
        let model = TrialRecapSheetPresentation.model(recap: recap, summary: sampleSummary())
        #expect(recap.mayMentionUpcomingCharge == false)
        #expect(model.mayMentionUpcomingCharge == false)
        #expect(model.primaryTitle == TrialRecapSheetPresentation.viewPlans)
        #expect(model.primaryAction == .viewPlans)
        #expect(model.body == "Premium access ends soon. Workout logging stays free after that.")
        for line in model.userFacingLines {
            #expect(!TrialRecapSheetPresentation.mentionsUpcomingChargeOrRenewal(line))
        }
        #expect(!model.body.localizedCaseInsensitiveContains("charged"))
        #expect(!model.body.localizedCaseInsensitiveContains("renew"))
        #expect(!model.body.contains("$5.99"))
        #expect(!model.body.contains("$49.99"))
    }

    @Test func kilogramPreference_convertsStoredPounds() {
        let model = TrialRecapSheetPresentation.model(
            recap: presentation(willRenew: false),
            summary: sampleSummary(),
            weightUnit: .kilograms
        )
        let volume = WeightStoreConversion.formatVolumeLbRep(18_420, unit: .kilograms)
        let lift = TrialRecapSheetPresentation.liftValue(
            TrialRecapTopLift(exerciseName: "Bench Press", weightLb: 185, reps: 5),
            unit: .kilograms
        )
        #expect(model.stats.first { $0.title == "Volume" }?.value == volume)
        #expect(volume.contains("kg"))
        #expect(!volume.contains("lb"))
        #expect(model.userFacingLines.contains(lift))
        #expect(lift.contains("kg"))
        #expect(!lift.contains("lb"))
        for line in model.userFacingLines {
            #expect(!TrialRecapSheetPresentation.mentionsUpcomingChargeOrRenewal(line))
        }
    }

    @Test func emptySummary_showsQuietEmptyStateWithoutChargeCopyWhenCancelled() {
        let recap = presentation(willRenew: false)
        let model = TrialRecapSheetPresentation.model(recap: recap, summary: .empty)
        #expect(model.emptyProgress == TrialRecapSheetPresentation.emptyProgress)
        for line in model.userFacingLines {
            #expect(!TrialRecapSheetPresentation.mentionsUpcomingChargeOrRenewal(line))
        }
    }

    @Test func presentationGate_retriesAnUnshownOfferAndIgnoresAProgrammaticReset() {
        #expect(
            TrialRecapPresentationGate.dropsUnpresentedOffer(
                hasOffer: true,
                sheetAppeared: false,
                blocked: true
            )
        )
        #expect(
            !TrialRecapPresentationGate.dropsUnpresentedOffer(
                hasOffer: true,
                sheetAppeared: true,
                blocked: true
            )
        )
        #expect(
            !TrialRecapPresentationGate.dropsUnpresentedOffer(
                hasOffer: true,
                sheetAppeared: false,
                blocked: false
            )
        )
        #expect(
            TrialRecapPresentationGate.acceptsAppearance(
                currentOfferID: "recap|annual|1",
                appearingOfferID: "recap|annual|1"
            )
        )
        #expect(
            !TrialRecapPresentationGate.acceptsAppearance(
                currentOfferID: nil,
                appearingOfferID: "recap|annual|1"
            )
        )
        #expect(
            !TrialRecapPresentationGate.recordsDismissal(
                sheetAppeared: false,
                actionAlreadyTracked: false
            )
        )
        #expect(
            TrialRecapPresentationGate.recordsDismissal(
                sheetAppeared: true,
                actionAlreadyTracked: false
            )
        )
        #expect(
            !TrialRecapPresentationGate.recordsDismissal(
                sheetAppeared: true,
                actionAlreadyTracked: true
            )
        )
    }

    @Test func offer_hidesWhenAlreadyShownAndBuildsSummaryInsideTheTrialWindow() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = now.addingTimeInterval(24 * 3_600)
        let details = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: true
        )
        let inWindow = TrialRecapWorkoutSnapshot(
            completedAt: expiration.addingTimeInterval(-3 * 24 * 3_600),
            sets: [TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 800)],
            topLifts: [TrialRecapLiftSnapshot(exerciseName: "Squat", weightLb: 225, reps: 5)]
        )
        let beforeTrial = TrialRecapWorkoutSnapshot(
            completedAt: expiration.addingTimeInterval(-20 * 24 * 3_600),
            sets: [TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 400)],
            topLifts: []
        )

        let offer = TrialRecapSheetPresentation.offer(
            details: details,
            productID: RevenueCatConfig.annualProductID,
            policy: .standard(now: now),
            alreadyShown: false,
            workouts: [inWindow, beforeTrial],
            personalRecords: []
        )
        #expect(offer?.summary.workoutsLogged == 1)
        #expect(offer?.summary.setsLogged == 1)
        #expect(offer?.presentation.mayMentionUpcomingCharge == true)

        let hidden = TrialRecapSheetPresentation.offer(
            details: details,
            productID: RevenueCatConfig.annualProductID,
            policy: .standard(now: now),
            alreadyShown: true,
            workouts: [inWindow],
            personalRecords: []
        )
        #expect(hidden == nil)
    }

    @Test @MainActor func lifecycleSync_schedulesOnceThenClearsAfterTheRecapIsShown() async {
        let suite = "fitlog.tests.recap.lifecycle.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = now.addingTimeInterval(5 * 24 * 3_600)
        let details = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: true
        )
        let dedupe = TrialRecapDedupeStore(defaults: defaults)
        let schedule = TrialRecapNotificationScheduleStore(defaults: defaults)
        let center = LifecycleRecordingCenter()

        await TrialRecapLifecycle.syncNotifications(
            details: details,
            productID: RevenueCatConfig.monthlyProductID,
            now: now,
            dedupeStore: dedupe,
            center: center,
            scheduleStore: schedule
        )
        #expect(await center.addedCount == 1)
        #expect(await center.isPending)

        await TrialRecapLifecycle.syncNotifications(
            details: details,
            productID: RevenueCatConfig.monthlyProductID,
            now: now,
            dedupeStore: dedupe,
            center: center,
            scheduleStore: schedule
        )
        #expect(await center.addedCount == 1)
        #expect(await center.isPending)

        dedupe.markShown(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration)
        await TrialRecapLifecycle.syncNotifications(
            details: details,
            productID: RevenueCatConfig.monthlyProductID,
            now: now,
            dedupeStore: dedupe,
            center: center,
            scheduleStore: schedule
        )
        #expect(await center.isPending == false)
    }

    private func presentation(willRenew: Bool) -> TrialRecapPresentation {
        TrialRecapPresentation(
            hoursRemaining: 36,
            willRenew: willRenew,
            copyKind: willRenew ? .renewingWillCharge : .cancelledAccessEnds,
            expirationDate: Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(36 * 3_600),
            dedupeKey: willRenew ? "recap|annual|renewing" : "recap|annual|cancelled"
        )
    }

    private func sampleSummary() -> TrialRecapSummary {
        TrialRecapSummary(
            workoutsLogged: 4,
            setsLogged: 62,
            totalVolumeLbRep: 18_420,
            personalRecordCount: 3,
            topLifts: [TrialRecapTopLift(exerciseName: "Bench Press", weightLb: 185, reps: 5)],
            trialStartedAt: Date(timeIntervalSince1970: 1_799_000_000),
            trialExpiresAt: Date(timeIntervalSince1970: 1_800_200_000)
        )
    }
}

private actor LifecycleRecordingCenter: TrialRecapNotificationCentering {
    private var added: [UNNotificationRequest] = []
    private var pending = false

    var addedCount: Int { added.count }
    var isPending: Bool { pending }

    func addTrialRecapRequest(_ request: UNNotificationRequest) async throws {
        added.append(request)
        pending = true
    }

    func clearTrialRecapNotifications(identifier: String) async {
        pending = false
    }

    func deliveredTrialRecapKey(identifier: String) async -> String? { nil }

    func hasPendingTrialRecap(identifier: String) async -> Bool { pending }
}
