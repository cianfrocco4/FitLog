//
//  HomeReadinessWhyPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeReadinessWhyPresentationTests {
    private var moderateAdjustment: ReadinessDailyPlanAdjustment {
        ReadinessDailyPlanAdjustment(
            mode: .moderateIntensity,
            setMultiplier: 0.75,
            targetRPEDelta: -1,
            headline: "Adjusted for moderate readiness.",
            reasons: [
                AdjustmentReason(
                    component: .sleep,
                    signalText: "You slept 5h 30m — shorter than the 7–8h target for lifters.",
                    direction: .drag
                ),
                AdjustmentReason(
                    component: .trainingLoad,
                    signalText: "High training load: 18 hard sets in the 72 hours before today.",
                    direction: .drag
                )
            ],
            missingHealthSignals: [],
            dataBasis: .fullHealth,
            confidence: .high,
            notes: ["Keep the main lifts, trim accessory volume."]
        )
    }

    @Test func pillTap_presentsHalfSheetInsteadOfInlineAccordion() {
        #expect(HomeReadinessWhyPresentation.usesInlineAccordion == false)
        #expect(HomeReadinessWhyPresentation.shouldPresentSheet(fromPillTap: true))
        #expect(!HomeReadinessWhyPresentation.shouldPresentSheet(fromPillTap: false))
        #expect(HomeReadinessWhyPresentation.sheetTitle == "Why today is adjusted")
        #expect(HomeReadinessWhyPresentation.pillTitle == "Adjusted for readiness")
        #expect(HomeReadinessWhyPresentation.doneTitle == "Done")
    }

    @Test func sheetContent_includesSummaryAndAllAdjustmentFactors() {
        let presentation = HomeReadinessWhyPresentation.make(
            adjustment: moderateAdjustment,
            summary: "Adjusted for moderate readiness · 9 sets"
        )

        #expect(presentation.showsPill)
        #expect(presentation.summary == "Adjusted for moderate readiness · 9 sets")
        #expect(presentation.factors.map(\.title) == ["Sleep", "Training load"])
        #expect(presentation.factors.map(\.detail) == [
            "You slept 5h 30m — shorter than the 7–8h target for lifters.",
            "High training load: 18 hard sets in the 72 hours before today."
        ])
        #expect(presentation.notes == ["Keep the main lifts, trim accessory volume."])
        #expect(presentation.medicalFooter == ReadinessDailyPlanAdjustment.medicalFooter)
        #expect(presentation.sheetAccessibilityLabel.contains("Why today is adjusted"))
        #expect(presentation.sheetAccessibilityLabel.contains("Sleep"))
        #expect(!presentation.sheetAccessibilityLabel.contains("Workout Log AI"))
    }

    @Test func homeHero_staysSteadyWhenSheetOpensAndCloses() {
        #expect(HomeReadinessWhyPresentation.homeHeroRemainsSteady(isSheetPresented: false))
        #expect(HomeReadinessWhyPresentation.homeHeroRemainsSteady(isSheetPresented: true))
        #expect(HomeReadinessWhyPresentation.usesInlineAccordion == false)
    }

    @Test func whySheet_keepsSnapshotWhenLiveBannerDisappears() {
        #expect(
            HomeReadinessWhyPresentation.shouldKeepSheetContent(
                hasSnapshot: true,
                hasLiveBanner: false
            )
        )
        #expect(
            HomeReadinessWhyPresentation.shouldKeepSheetContent(
                hasSnapshot: false,
                hasLiveBanner: true
            )
        )
        #expect(
            !HomeReadinessWhyPresentation.shouldKeepSheetContent(
                hasSnapshot: false,
                hasLiveBanner: false
            )
        )

        let session = HomeReadinessWhySheetSession.make(
            workoutID: UUID(),
            dayKey: "2026-12-23",
            bannerLine: "Adjusted for moderate readiness · 9 sets",
            adjustment: moderateAdjustment,
            plannedExercises: [],
            showsConnectHealth: false,
            connectHealthTitle: "Connect Apple Health"
        )
        #expect(session.presentation.summary == "Adjusted for moderate readiness · 9 sets")
        #expect(session.presentation.factors.count == 2)
        #expect(session.dayKey == "2026-12-23")

        let refreshed = HomeReadinessWhySheetSession.make(
            workoutID: session.id,
            dayKey: session.dayKey,
            bannerLine: "Adjusted for full readiness · 12 sets",
            adjustment: moderateAdjustment,
            plannedExercises: [],
            showsConnectHealth: true,
            connectHealthTitle: "Check Apple Health access"
        )
        let resolved = HomeReadinessWhyPresentation.resolvedSheetSession(
            live: refreshed,
            snapshot: session
        )
        #expect(resolved?.presentation.summary == "Adjusted for full readiness · 12 sets")
        #expect(resolved?.showsConnectHealth == true)
        #expect(
            HomeReadinessWhyPresentation.resolvedSheetSession(
                live: nil,
                snapshot: session
            )?.presentation.summary == "Adjusted for moderate readiness · 9 sets"
        )

        let otherWorkout = HomeReadinessWhySheetSession.make(
            workoutID: UUID(),
            dayKey: "2026-12-24",
            bannerLine: "Train as planned.",
            adjustment: moderateAdjustment,
            plannedExercises: [],
            showsConnectHealth: false,
            connectHealthTitle: "Connect Apple Health"
        )
        #expect(
            HomeReadinessWhyPresentation.resolvedSheetSession(
                live: otherWorkout,
                snapshot: session
            )?.id == session.id
        )
        #expect(moderateAdjustment.showsTargetToggle(overlayActive: false))
        #expect(
            ReadinessDailyPlanAdjustment(
                mode: .asPlanned,
                setMultiplier: 1,
                targetRPEDelta: 0,
                headline: "Train as planned.",
                reasons: [],
                missingHealthSignals: [],
                dataBasis: .fullHealth,
                confidence: .high,
                notes: []
            ).showsTargetToggle(overlayActive: true)
        )
        #expect(
            !ReadinessDailyPlanAdjustment(
                mode: .asPlanned,
                setMultiplier: 1,
                targetRPEDelta: 0,
                headline: "Train as planned.",
                reasons: [],
                missingHealthSignals: [],
                dataBasis: .fullHealth,
                confidence: .high,
                notes: []
            ).showsTargetToggle(overlayActive: false)
        )
    }

    @Test func insufficientData_hidesAdjustedPill() {
        let presentation = HomeReadinessWhyPresentation.make(
            adjustment: ReadinessDailyPlanAdjustment(
                mode: .insufficientData,
                setMultiplier: 1,
                targetRPEDelta: 0,
                headline: ReadinessDailyPlanAdjustment.insufficientDataWhy,
                reasons: [],
                missingHealthSignals: ["sleep"],
                dataBasis: .none,
                confidence: .low,
                notes: []
            ),
            summary: ReadinessDailyPlanAdjustment.insufficientDataWhy
        )
        #expect(!presentation.showsPill)
        #expect(presentation.missingHealthNote != nil)
    }
}
