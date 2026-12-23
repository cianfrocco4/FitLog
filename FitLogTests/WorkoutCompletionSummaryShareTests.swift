//
//  WorkoutCompletionSummaryShareTests.swift
//  FitLogTests
//

import CoreGraphics
import XCTest
@testable import FitLog

final class WorkoutCompletionSummaryShareTests: XCTestCase {

    func testShareLinesIncludesCardioTotalsWhenBreakdownEmpty() {
        let summary = WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Morning Run",
            durationSeconds: 1800,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 0,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1800,
            totalCardioDistanceMeters: 5000,
            cardioSegmentCount: 2
        )
        let text = summary.shareLines(displayUnit: .pounds)
        XCTAssertTrue(text.contains("Cardio:"))
        XCTAssertTrue(text.contains("30:00") || text.contains("0:30"))
        XCTAssertTrue(text.contains("km") || text.contains("m"))
    }

    func testShareLinesUsesCardioSummaryForCardioExerciseRow() {
        let summary = WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Intervals",
            durationSeconds: 2400,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: 0,
            exerciseBreakdown: [
                WorkoutCompletionExerciseLine(
                    exerciseName: "Treadmill",
                    workingSetCount: 6,
                    volumePounds: 0,
                    newPRSetCount: 0,
                    cardioSummary: "24:00 · 8.5 km"
                )
            ],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: 1440,
            totalCardioDistanceMeters: 8500,
            cardioSegmentCount: 6
        )
        let text = summary.shareLines(displayUnit: .pounds)
        XCTAssertTrue(text.contains("24:00 · 8.5 km"))
        XCTAssertFalse(text.contains("0 sets"))
    }

    func testShareLinesAppendsCanonicalStoreAttribution() {
        XCTAssertEqual(AppBrand.name, "Carbide")
        XCTAssertEqual(AppBrand.wordmark, "CARBIDE")
        XCTAssertEqual(AppBrand.appStoreSearchHint, "Carbide")
        XCTAssertEqual(
            AppBrand.appStoreURL.absoluteString,
            "https://apps.apple.com/app/id6759616774"
        )
        XCTAssertEqual(
            AppBrand.appStoreReviewURL.absoluteString,
            "https://apps.apple.com/app/id6759616774?action=write-review"
        )
        XCTAssertEqual(
            AppBrand.storeCreditLine,
            "Logged with Carbide: https://apps.apple.com/app/id6759616774"
        )
        XCTAssertEqual(
            AppBrand.storeSearchLine,
            "(Search \"Carbide\" on the App Store)"
        )

        let text = strengthSummary().shareLines(displayUnit: .pounds)
        XCTAssertTrue(text.hasPrefix("Carbide — Push Day"))
        XCTAssertTrue(text.contains("Working sets: 12"))
        XCTAssertTrue(text.contains("Volume: 4500 lb"))
        XCTAssertTrue(text.hasSuffix("\(AppBrand.storeCreditLine)\n\(AppBrand.storeSearchLine)"))
        XCTAssertTrue(text.contains(AppBrand.appStoreCampaignURL(campaign: AppBrand.textShareCampaign).absoluteString))
        XCTAssertTrue(text.contains(AppBrand.appStoreSearchHint))
        XCTAssertEqual(
            text.components(separatedBy: AppBrand.appStoreCampaignURL(campaign: AppBrand.textShareCampaign).absoluteString).count - 1,
            1
        )

        let sets = text.range(of: "Working sets:")
        let credit = text.range(of: AppBrand.storeCreditLine)
        XCTAssertNotNil(sets)
        XCTAssertNotNil(credit)
        XCTAssertLessThan(sets!.lowerBound, credit!.lowerBound)
    }

    func testShareCaptionStrengthAndUnits() {
        let pounds = strengthSummary().shareCaption(displayUnit: .pounds)
        XCTAssertEqual(
            pounds,
            "Push Day done: 12 sets · 4500 lb\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(pounds.contains("PR"))

        let stored = WeightStoreConversion.storedPounds(displayValue: 100, unit: .kilograms)
        let kilograms = strengthSummary(volume: stored).shareCaption(displayUnit: .kilograms)
        XCTAssertEqual(
            kilograms,
            "Push Day done: 12 sets · 100 kg\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(kilograms.contains(" lb"))
    }

    func testShareCaptionStrengthWithPersonalRecords() {
        let one = strengthSummary(personalRecords: 1).shareCaption(displayUnit: .pounds)
        XCTAssertEqual(
            one,
            "Push Day done: 12 sets · 4500 lb · 1 PR\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(one.contains("1 PRs"))

        let three = strengthSummary(personalRecords: 3).shareCaption(displayUnit: .pounds)
        XCTAssertTrue(three.contains("12 sets · 4500 lb · 3 PRs"))
        XCTAssertTrue(three.hasSuffix(AppBrand.storeCreditLine))
    }

    func testShareCaptionMixedUsesSetsAndVolume() {
        let summary = strengthSummary(
            name: "Push + Row",
            sets: 8,
            volume: 2000,
            cardioSeconds: 600,
            cardioMeters: 2000,
            cardioSegments: 2
        )
        let text = summary.shareCaption(displayUnit: .pounds)
        XCTAssertEqual(
            text,
            "Push + Row done: 8 sets · 2000 lb\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(text.contains("0 sets"))
        XCTAssertTrue(text.contains(AppBrand.appStoreCampaignURL(campaign: AppBrand.imageShareCampaign).absoluteString))

        let kg = summary.shareCaption(displayUnit: .kilograms)
        XCTAssertTrue(kg.contains("8 sets"))
        XCTAssertTrue(kg.contains("kg"))
        XCTAssertFalse(kg.contains(" lb"))
    }

    func testShareCaptionCardioOnlyOmitsZeroSets() {
        let summary = cardioSummary()
        let text = summary.shareCaption(displayUnit: .pounds)
        XCTAssertEqual(
            text,
            "Morning Run done: 30:00 · 5.00 km\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(text.contains("0 sets"))
        XCTAssertFalse(text.contains("sets"))

        let noDistance = cardioSummary(distanceMeters: 0, duration: 1200)
        XCTAssertEqual(
            noDistance.shareCaption(displayUnit: .kilograms),
            "Morning Run done: 20:00\n\(AppBrand.storeCreditLine)"
        )
        XCTAssertFalse(noDistance.shareCaption(displayUnit: .kilograms).contains("0 sets"))

        let withPR = cardioSummary(personalRecords: 1).shareCaption(displayUnit: .pounds)
        XCTAssertTrue(withPR.contains("30:00 · 5.00 km · 1 PR"))
        XCTAssertFalse(withPR.contains("0 sets"))
    }

    func testVariantAutoSelectionNeverPicksMilestone() {
        XCTAssertEqual(ShareCardVariant.automatic(personalRecordCount: 0), .summary)
        XCTAssertEqual(ShareCardVariant.automatic(personalRecordCount: 1), .prCelebration)
        XCTAssertEqual(ShareCardVariant.automatic(personalRecordCount: 4), .prCelebration)
        XCTAssertNotEqual(ShareCardVariant.automatic(personalRecordCount: 0), .milestone)
        XCTAssertNotEqual(ShareCardVariant.automatic(personalRecordCount: 2), .milestone)

        let quiet = strengthSummary(dayStreak: 100, weekStreak: 52)
        XCTAssertEqual(quiet.automaticShareVariant, .summary)
        XCTAssertEqual(quiet.shareMilestone?.kind, .dayStreak)
        XCTAssertEqual(quiet.shareMilestone?.value, 100)
        XCTAssertEqual(quiet.shareVariantChoices, [.summary, .milestone])

        let prs = strengthSummary(personalRecords: 2, dayStreak: 30, weekStreak: 12)
        XCTAssertEqual(prs.automaticShareVariant, .prCelebration)
        XCTAssertEqual(prs.shareVariantChoices, [.summary, .prCelebration, .milestone])
        XCTAssertNotEqual(prs.automaticShareVariant, .milestone)

        let noMilestone = strengthSummary(personalRecords: 1, dayStreak: 6, weekStreak: 3)
        XCTAssertNil(noMilestone.shareMilestone)
        XCTAssertEqual(noMilestone.shareVariantChoices, [.summary, .prCelebration])
        XCTAssertEqual(ShareCardFormat.default, .portrait4x5)
    }

    func testMilestoneDetectionThresholds() {
        XCTAssertNil(ShareCardMilestone.detect(dayStreak: 0, weekStreak: 0))
        XCTAssertNil(ShareCardMilestone.detect(dayStreak: 6, weekStreak: 3))
        XCTAssertNil(ShareCardMilestone.detect(dayStreak: -1, weekStreak: 2))

        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 7, weekStreak: 0), milestone(.dayStreak, 7))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 8, weekStreak: 4), milestone(.dayStreak, 7))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 29, weekStreak: 12), milestone(.dayStreak, 7))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 30, weekStreak: 0), milestone(.dayStreak, 30))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 99, weekStreak: 52), milestone(.dayStreak, 30))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 100, weekStreak: 0), milestone(.dayStreak, 100))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 140, weekStreak: 80), milestone(.dayStreak, 100))

        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 0, weekStreak: 4), milestone(.weekConsistency, 4))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 6, weekStreak: 11), milestone(.weekConsistency, 4))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 0, weekStreak: 12), milestone(.weekConsistency, 12))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 1, weekStreak: 51), milestone(.weekConsistency, 12))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 0, weekStreak: 52), milestone(.weekConsistency, 52))
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 3, weekStreak: 80), milestone(.weekConsistency, 52))

        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 7, weekStreak: 52)?.label, "day streak")
        XCTAssertEqual(ShareCardMilestone.detect(dayStreak: 0, weekStreak: 12)?.label, "week consistency")
    }

    func testShareCardFormatExportSizes() {
        XCTAssertEqual(ShareCardFormat.exportScale, 3)

        XCTAssertEqual(ShareCardFormat.story9x16.pointSize, CGSize(width: 360, height: 640))
        XCTAssertEqual(ShareCardFormat.portrait4x5.pointSize, CGSize(width: 360, height: 450))
        XCTAssertEqual(ShareCardFormat.square1x1.pointSize, CGSize(width: 360, height: 360))

        XCTAssertEqual(ShareCardFormat.story9x16.exportPixelSize, CGSize(width: 1080, height: 1920))
        XCTAssertEqual(ShareCardFormat.portrait4x5.exportPixelSize, CGSize(width: 1080, height: 1350))
        XCTAssertEqual(ShareCardFormat.square1x1.exportPixelSize, CGSize(width: 1080, height: 1080))

        XCTAssertEqual(ShareCardFormat.story9x16.topInset, 83)
        XCTAssertEqual(ShareCardFormat.story9x16.bottomInset, 113)

        XCTAssertEqual(ShareCardFormat.story9x16.exerciseRowLimit(for: .summary), 10)
        XCTAssertEqual(ShareCardFormat.portrait4x5.exerciseRowLimit(for: .summary), 6)
        XCTAssertEqual(ShareCardFormat.square1x1.exerciseRowLimit(for: .summary), 4)
        XCTAssertGreaterThan(ShareCardFormat.story9x16.exerciseRowLimit(for: .prCelebration), 0)
        XCTAssertEqual(ShareCardFormat.portrait4x5.exerciseRowLimit(for: .prCelebration), 0)
        XCTAssertEqual(ShareCardFormat.square1x1.exerciseRowLimit(for: .prCelebration), 0)
        XCTAssertEqual(ShareCardFormat.story9x16.exerciseRowLimit(for: .milestone), 0)
        XCTAssertGreaterThanOrEqual(ShareCardCopy.minimumFooterPointSize, 8 as CGFloat)
    }

    func testReadinessShareDefaultsOffUntilOptedIn() {
        XCTAssertFalse(ShareCardReadiness.includeByDefault)
        XCTAssertNil(ShareCardReadiness.displayedScore(optIn: false, score: 88))
        XCTAssertNil(ShareCardReadiness.displayedScore(optIn: true, score: nil))
        XCTAssertNil(ShareCardReadiness.displayedScore(optIn: true, score: 0))
        XCTAssertNil(ShareCardReadiness.displayedScore(optIn: true, score: -4))
        XCTAssertNil(ShareCardReadiness.displayedScore(optIn: true, score: 101))
        XCTAssertEqual(ShareCardReadiness.displayedScore(optIn: true, score: 88), 88)
        XCTAssertEqual(ShareCardReadiness.normalized(0), nil)
        XCTAssertEqual(ShareCardReadiness.normalized(88), 88)

        let scored = strengthSummary(readinessScore: 88)
        XCTAssertEqual(scored.readinessScore, 88)
        XCTAssertTrue(scored.hasShareableReadiness)

        let lines = scored.shareLines(displayUnit: .pounds)
        XCTAssertFalse(lines.localizedCaseInsensitiveContains("readiness"))
        XCTAssertFalse(lines.contains("88"))

        let caption = scored.shareCaption(displayUnit: .pounds)
        XCTAssertFalse(caption.localizedCaseInsensitiveContains("readiness"))
        XCTAssertFalse(caption.contains("88"))

        let optedIn = scored.shareCaption(displayUnit: .pounds, includeReadiness: true)
        XCTAssertTrue(optedIn.contains("Readiness 88"))
        XCTAssertTrue(optedIn.contains(AppBrand.appStoreCampaignURL(campaign: AppBrand.imageShareCampaign).absoluteString))
        XCTAssertFalse(optedIn.localizedCaseInsensitiveContains("premium"))

        let missing = strengthSummary()
        XCTAssertNil(missing.readinessScore)
        XCTAssertFalse(missing.hasShareableReadiness)
        XCTAssertFalse(
            missing.shareCaption(displayUnit: .pounds, includeReadiness: true)
                .localizedCaseInsensitiveContains("readiness")
        )
        XCTAssertNil(missing.readinessSharePhrase(includeReadiness: true))
    }

    func testCampaignURLFormattingAndPlainFallback() {
        XCTAssertNil(AppBrand.appStoreCampaignProviderToken)
        XCTAssertEqual(
            AppBrand.appStoreCampaignURL(campaign: "pr-share-card").absoluteString,
            "https://apps.apple.com/app/id6759616774"
        )
        XCTAssertEqual(
            AppBrand.appStoreCampaignURL(campaign: "pr-share-card", providerToken: nil).absoluteString,
            AppBrand.appStoreURL.absoluteString
        )
        XCTAssertEqual(
            AppBrand.appStoreCampaignURL(campaign: "pr-share-card", providerToken: "").absoluteString,
            AppBrand.appStoreURL.absoluteString
        )
        XCTAssertEqual(
            AppBrand.appStoreCampaignURL(campaign: "PR Share Card!!", providerToken: "123456").absoluteString,
            "https://apps.apple.com/app/id6759616774?pt=123456&ct=prsharecard&mt=8"
        )
        XCTAssertEqual(
            AppBrand.appStoreCampaignURL(campaign: AppBrand.imageShareCampaign, providerToken: "tok_en").absoluteString,
            "https://apps.apple.com/app/id6759616774?pt=tok_en&ct=pr-share-card&mt=8"
        )
        let long = String(repeating: "a", count: 50)
        XCTAssertEqual(AppBrand.sanitizedCampaignToken(long).count, 40)
        XCTAssertEqual(AppBrand.imageShareCampaign, "pr-share-card")
        XCTAssertEqual(AppBrand.textShareCampaign, "workout-share-text")
    }

    func testShareCaptionAndLinesContainChosenURLOnceAndSearchHint() {
        let caption = strengthSummary().shareCaption(displayUnit: .pounds)
        let lines = strengthSummary().shareLines(displayUnit: .pounds)
        let imageURL = AppBrand.appStoreCampaignURL(campaign: AppBrand.imageShareCampaign).absoluteString
        let textURL = AppBrand.appStoreCampaignURL(campaign: AppBrand.textShareCampaign).absoluteString
        XCTAssertEqual(caption.components(separatedBy: imageURL).count - 1, 1)
        XCTAssertFalse(caption.contains(AppBrand.storeSearchLine))
        XCTAssertEqual(lines.components(separatedBy: textURL).count - 1, 1)
        XCTAssertTrue(lines.contains(AppBrand.storeSearchLine))
        XCTAssertTrue(lines.contains(AppBrand.appStoreSearchHint))
    }

    func testStoryFooterPrintsURLAndQRDefaultsOff() {
        XCTAssertTrue(ShareCardCopy.showsPrintedAppStoreURL(for: .story9x16))
        XCTAssertFalse(ShareCardCopy.showsPrintedAppStoreURL(for: .portrait4x5))
        XCTAssertFalse(ShareCardCopy.showsPrintedAppStoreURL(for: .square1x1))
        XCTAssertEqual(ShareCardCopy.footerAppStoreURLLine, "apps.apple.com/app/id6759616774")
        XCTAssertFalse(ShareCardCopy.showQRCodeByDefault)
        XCTAssertGreaterThanOrEqual(ShareCardCopy.minimumFooterPointSize, 9)
        XCTAssertEqual(ShareCardFormat.story9x16.bottomInset, 113)
        XCTAssertFalse(ShareCardCopy.footerAppStoreURLLine.contains("@"))
        XCTAssertNil(ShareCardCopy.footerAppStoreURLLine.range(of: "carbidegym"))
        XCTAssertNil(ShareCardCopy.footerAppStoreURLLine.range(of: "carbideapp"))
    }

    @MainActor
    func testShareCompletedIncrementsOnlyWhenCompleted() {
        let suiteName = "fitlog.tests.share-funnel.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = FunnelAnalyticsStore(defaults: defaults)
        let service = AnalyticsService(sink: ShareFunnelTestSink(), store: store)

        ShareFunnelAnalytics.recordPreviewOpened(
            variant: .prCelebration,
            format: .story9x16,
            analytics: service
        )
        XCTAssertEqual(service.funnelSnapshot.sharePreviewOpenedCount, 1)
        XCTAssertEqual(service.funnelSnapshot.lastSharePreviewVariant, "pr")
        XCTAssertEqual(service.funnelSnapshot.lastSharePreviewFormat, "story_9x16")

        ShareFunnelAnalytics.recordShareCompleted(
            completed: false,
            variant: .summary,
            format: .portrait4x5,
            channel: .image,
            analytics: service
        )
        XCTAssertEqual(service.funnelSnapshot.shareCompletedCount, 0)

        ShareFunnelAnalytics.recordShareCompleted(
            completed: true,
            variant: .milestone,
            format: .square1x1,
            channel: .image,
            analytics: service
        )
        XCTAssertEqual(service.funnelSnapshot.shareCompletedCount, 1)
        XCTAssertEqual(service.funnelSnapshot.lastShareCompletedVariant, "milestone")
        XCTAssertEqual(service.funnelSnapshot.lastShareCompletedFormat, "square_1x1")
        XCTAssertEqual(service.funnelSnapshot.lastShareCompletedChannel, "image")

        ShareFunnelAnalytics.recordShareCompleted(
            completed: true,
            variant: .summary,
            format: nil,
            channel: .text,
            analytics: service
        )
        XCTAssertEqual(service.funnelSnapshot.shareCompletedCount, 2)
        XCTAssertEqual(service.funnelSnapshot.lastShareCompletedChannel, "text")

        let leaked = AnalyticsPrivacy.sanitize(
            event: .shareCompleted,
            properties: [
                "variant": "pr",
                "format": "story_9x16",
                "channel": "image",
                "email": "user@example.com"
            ]
        )
        XCTAssertEqual(leaked, ["variant": "pr", "format": "story_9x16", "channel": "image"])
    }

    func testShareTextOmitsPricingAndTierCopy() {
        let samples = [
            strengthSummary(personalRecords: 2).shareLines(displayUnit: .pounds),
            strengthSummary(personalRecords: 2).shareCaption(displayUnit: .kilograms),
            cardioSummary().shareLines(displayUnit: .pounds),
            cardioSummary().shareCaption(displayUnit: .kilograms),
            strengthSummary().shareSecondaryLine(displayUnit: .pounds),
            AppBrand.storeCreditLine,
            AppBrand.storeSearchLine,
            ShareCardCopy.footerBrand,
            ShareCardCopy.footerStoreLine,
            ShareCardCopy.footerSearchLine,
            ShareCardCopy.footerAppStoreURLLine
        ]
        let banned = ["$", "99.99", "Premium", "Pro", "lifetime"]
        for sample in samples {
            for word in banned {
                XCTAssertFalse(
                    sample.contains(word),
                    "\(word) appeared in share text: \(sample)"
                )
            }
        }
    }

    @MainActor
    private final class ShareFunnelTestSink: AnalyticsSink {
        func track(_ event: AnalyticsEvent, properties: [String: String]) {}
    }

    private func milestone(
        _ kind: ShareCardMilestone.Kind,
        _ value: Int
    ) -> ShareCardMilestone {
        ShareCardMilestone(kind: kind, value: value)
    }

    private func strengthSummary(
        name: String = "Push Day",
        sets: Int = 12,
        volume: Double = 4500,
        personalRecords: Int = 0,
        cardioSeconds: Int = 0,
        cardioMeters: Double = 0,
        cardioSegments: Int = 0,
        dayStreak: Int = 0,
        weekStreak: Int = 0,
        readinessScore: Int? = nil
    ) -> WorkoutCompletionSummary {
        WorkoutCompletionSummary(
            id: UUID(),
            workoutName: name,
            durationSeconds: 2700,
            totalSets: sets,
            totalVolumePounds: volume,
            exercisesWithSets: 4,
            totalResolvedExercises: 5,
            personalRecordCount: personalRecords,
            exerciseBreakdown: [],
            personalRecordHighlights: personalRecords > 0 ? ["Back Squat — Max weight"] : [],
            totalCardioDurationSeconds: cardioSeconds,
            totalCardioDistanceMeters: cardioMeters,
            cardioSegmentCount: cardioSegments,
            dayStreak: dayStreak,
            weekStreak: weekStreak,
            readinessScore: readinessScore
        )
    }

    private func cardioSummary(
        personalRecords: Int = 0,
        distanceMeters: Double = 5000,
        duration: Int = 1800
    ) -> WorkoutCompletionSummary {
        WorkoutCompletionSummary(
            id: UUID(),
            workoutName: "Morning Run",
            durationSeconds: duration,
            totalSets: 0,
            totalVolumePounds: 0,
            exercisesWithSets: 1,
            totalResolvedExercises: 1,
            personalRecordCount: personalRecords,
            exerciseBreakdown: [],
            personalRecordHighlights: [],
            totalCardioDurationSeconds: duration,
            totalCardioDistanceMeters: distanceMeters,
            cardioSegmentCount: 1
        )
    }
}
