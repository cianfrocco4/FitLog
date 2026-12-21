//
//  PlanTabSpotlightGeometryTests.swift
//  FitLogTests
//

import CoreGraphics
import Testing
@testable import FitLog

@Suite
struct PlanTabSpotlightGeometryTests {
    private let canvas = CGSize(width: 393, height: 852)
    private let safeBottom: CGFloat = 34

    @Test func legacyEstimate_placesPlanInSecondSlotAboveSafeArea() {
        let rect = PlanTabSpotlightGeometry.estimatedLegacyPlanItemRect(
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        #expect(rect.minX == canvas.width / 5)
        #expect(rect.width == canvas.width / 5)
        #expect(rect.height == PlanTabSpotlightGeometry.legacyBarHeight)
        #expect(rect.maxY == canvas.height - safeBottom)
        #expect(rect.maxY <= canvas.height - safeBottom)
    }

    @Test func floatingEstimate_insetsPlanFurtherRightAndHigherThanLegacy() {
        let legacy = PlanTabSpotlightGeometry.estimatedLegacyPlanItemRect(
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        let floating = PlanTabSpotlightGeometry.estimatedFloatingPlanItemRect(
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        #expect(floating.minX > legacy.minX)
        #expect(floating.minY < legacy.minY)
        #expect(floating.maxY <= canvas.height - safeBottom)
        #expect(floating.minX >= PlanTabSpotlightGeometry.floatingHorizontalInset)
    }

    @Test func clampHole_stopsBleedIntoBottomSafeArea() {
        let bleeding = CGRect(x: 80, y: 790, width: 78, height: 70)
        let clamped = PlanTabSpotlightGeometry.clampHole(
            bleeding,
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        #expect(!clamped.isNull)
        #expect(clamped.maxY <= canvas.height - safeBottom)
        #expect(clamped.minY == bleeding.minY)
    }

    @Test func planItemRect_usesSecondFifthOfMeasuredBar() {
        let bar = CGRect(x: 21, y: 746, width: 351, height: 62)
        let plan = PlanTabSpotlightGeometry.planItemRect(inTabBar: bar)
        #expect(plan.minX == 21 + 351 / CGFloat(5))
        #expect(plan.width == 351 / CGFloat(5))
        #expect(plan.minY == bar.minY)
        #expect(plan.height == bar.height)
    }

    @Test func paddedThenClampedFloatingHole_staysAboveHomeIndicator() {
        let item = PlanTabSpotlightGeometry.estimatedFloatingPlanItemRect(
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        let padded = PlanTabSpotlightGeometry.paddedHole(around: item)
        let hole = PlanTabSpotlightGeometry.clampHole(
            padded,
            canvas: canvas,
            safeAreaBottom: safeBottom
        )
        #expect(hole.maxY <= canvas.height - safeBottom)
        #expect(hole.minX > 0)
    }
}
