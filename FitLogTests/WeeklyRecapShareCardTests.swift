//
//  WeeklyRecapShareCardTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct WeeklyRecapShareCardTests {
    @Test func attribution_usesCanonicalAppStoreURLAndQRDefaultOff() {
        #expect(WeeklyMomentumShareCardCopy.footerAppStoreURLLine == "apps.apple.com/app/id6759616774")
        #expect(WeeklyMomentumShareCardCopy.showQRCodeByDefault == false)
        #expect(ShareCardCopy.showQRCodeByDefault == false)
        #expect(AppBrand.appStoreURL.absoluteString == "https://apps.apple.com/app/id6759616774")
        #expect(WeeklyMomentumShareCardCopy.footerBrand == "CARBIDE")
        #expect(!WeeklyMomentumShareCardCopy.footerBrand.localizedCaseInsensitiveContains("Workout Log AI"))
    }

    @Test func model_mapsHeroMetricsAndLockBadge() {
        let recap = WeeklyRecap(
            weekKey: "2026-W52",
            weekStart: Date(),
            weekEndExclusive: Date(),
            sessionsCompleted: 3,
            sessionsPlanned: 4,
            volumeLbRep: 10_000,
            volumePriorWeekLbRep: 8_000,
            volumeDeltaFraction: 0.25,
            prCount: 2,
            prHighlight: "Bench Press 185 lb",
            topMuscles: [WeeklyRecapMuscleShare(name: "Chest", volumeLbRep: 4000)],
            dayStreak: 8,
            consistencyLockActive: true,
            consistencyLockReasonTitle: "Travel",
            isEmptyWeek: false,
            headline: "Weekly recap · planned pause",
            sessionsLine: "Training stayed paused this week.",
            volumeLine: "Volume 10000 lb·rep.",
            prLine: "2 PRs",
            musclesLine: "Top muscles: Chest.",
            streakLine: "Streak held.",
            consistencyLine: "Consistency Lock · Travel."
        )
        let model = WeeklyMomentumShareCardModel.make(from: recap, unit: .pounds)
        #expect(!model.weekRangeLine.isEmpty)
        #expect(model.sessionsValue == "3/4")
        #expect(model.prValue == "2 PRs")
        #expect(model.musclesValue.contains("Chest"))
        #expect(model.streakBadge.contains("Lock"))
        #expect(model.consistencyBadge == "Zero-guilt pause")
        #expect(model.footerAppStoreURLLine == "apps.apple.com/app/id6759616774")
        #expect(model.showQRCodeByDefault == false)
        #expect(model.footerBrand == AppBrand.wordmark)
    }
}
