//
//  PlanTabSpotlightGeometry.swift
//  FitLog
//
//  Pure geometry for the Plan tab coachmark. Live frames come from the tab bar;
//  these helpers cover fallback estimates and safe-area clamping.
//

import CoreGraphics
import Foundation

enum PlanTabSpotlightGeometry {
    static let tabCount = 5
    static let planTabIndex = 1
    static let legacyBarHeight: CGFloat = 49
    static let floatingBarHeight: CGFloat = 62
    static let floatingHorizontalInset: CGFloat = 21
    static let floatingBottomGap: CGFloat = 10
    static let holePadding: CGFloat = 8
    static let calloutGap: CGFloat = 16
    static let minimumHoleSide: CGFloat = 8

    /// iOS 18-style full-width tab bar. Plan is the second of five items.
    /// The hole sits above the home-indicator safe area.
    static func estimatedLegacyPlanItemRect(
        canvas: CGSize,
        safeAreaBottom: CGFloat
    ) -> CGRect {
        let tabWidth = canvas.width / CGFloat(tabCount)
        let safeBottom = max(0, safeAreaBottom)
        let barTop = canvas.height - safeBottom - legacyBarHeight
        return CGRect(
            x: tabWidth * CGFloat(planTabIndex),
            y: barTop,
            width: tabWidth,
            height: legacyBarHeight
        )
    }

    /// iOS 26 floating pill. The bar is inset from the screen edges and sits
    /// above the home indicator, so Plan is further right and higher than the
    /// legacy `width / 5` estimate.
    static func estimatedFloatingPlanItemRect(
        canvas: CGSize,
        safeAreaBottom: CGFloat
    ) -> CGRect {
        let safeBottom = max(0, safeAreaBottom)
        let barWidth = max(0, canvas.width - floatingHorizontalInset * 2)
        let tabWidth = barWidth / CGFloat(tabCount)
        let barTop = canvas.height - safeBottom - floatingBottomGap - floatingBarHeight
        return CGRect(
            x: floatingHorizontalInset + tabWidth * CGFloat(planTabIndex),
            y: barTop,
            width: tabWidth,
            height: floatingBarHeight
        )
    }

    static func estimatedPlanItemRect(
        canvas: CGSize,
        safeAreaBottom: CGFloat,
        usesFloatingTabBar: Bool
    ) -> CGRect {
        if usesFloatingTabBar {
            return estimatedFloatingPlanItemRect(canvas: canvas, safeAreaBottom: safeAreaBottom)
        }
        return estimatedLegacyPlanItemRect(canvas: canvas, safeAreaBottom: safeAreaBottom)
    }

    /// Split a measured tab-bar (or platter) rect into the Plan item slot.
    static func planItemRect(inTabBar bar: CGRect) -> CGRect {
        guard bar.width > minimumHoleSide, bar.height > minimumHoleSide else { return bar }
        let tabWidth = bar.width / CGFloat(tabCount)
        return CGRect(
            x: bar.minX + tabWidth * CGFloat(planTabIndex),
            y: bar.minY,
            width: tabWidth,
            height: bar.height
        )
    }

    static func paddedHole(around rect: CGRect) -> CGRect {
        rect.insetBy(dx: -holePadding, dy: -holePadding)
    }

    /// Keep the cutout on-canvas and above the bottom safe area so it cannot
    /// bleed through the home indicator or cover content below the tab bar.
    static func clampHole(
        _ hole: CGRect,
        canvas: CGSize,
        safeAreaTop: CGFloat = 0,
        safeAreaBottom: CGFloat
    ) -> CGRect {
        let canvasRect = CGRect(origin: .zero, size: canvas)
        var clamped = hole.intersection(canvasRect)
        guard !clamped.isNull, clamped.width > 1, clamped.height > 1 else {
            return .null
        }

        let maxY = canvas.height - max(0, safeAreaBottom)
        if clamped.maxY > maxY {
            clamped.size.height = max(0, maxY - clamped.minY)
        }

        let minY = max(0, safeAreaTop)
        if clamped.minY < minY {
            let overflow = minY - clamped.minY
            clamped.origin.y = minY
            clamped.size.height = max(0, clamped.height - overflow)
        }

        if clamped.maxX > canvas.width {
            clamped.size.width = max(0, canvas.width - clamped.minX)
        }
        if clamped.minX < 0 {
            clamped.size.width += clamped.minX
            clamped.origin.x = 0
        }

        if clamped.width < minimumHoleSide || clamped.height < minimumHoleSide {
            return .null
        }
        return clamped
    }

    static func tooltipBottomInset(safeAreaBottom: CGFloat) -> CGFloat {
        max(24, max(0, safeAreaBottom) + 12)
    }
}
