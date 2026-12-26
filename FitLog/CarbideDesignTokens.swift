//
//  CarbideDesignTokens.swift
//  FitLog
//
//  Apple HIG-first spacing, typography, corner radii, and tap targets.
//  Complements FitlogPalette (color) and CarbideChrome (surfaces).
//  Core screens adopt these tokens in a later change; this file is the source of truth.
//

import SwiftUI

/// Locked 4-point spacing scale. Values stay on the 4pt grid; `xs` and larger
/// even steps also sit on the 8pt grid used for screen rhythm.
enum CarbideSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32

    /// Standard screen inset. Matches `md`.
    static let screenHorizontalMargin: CGFloat = md
    /// Gap between stacked sections. Matches `xl`.
    static let sectionGap: CGFloat = xl
    /// Inner padding for cards and grouped containers. Matches `md`.
    static let cardPadding: CGFloat = md
    /// Vertical padding for list and grouped rows. Matches `sm`.
    static let rowVerticalPadding: CGFloat = sm
    /// Horizontal padding inside numeric and status pills. Matches `sm`.
    static let pillHorizontalPadding: CGFloat = sm
    /// Vertical padding inside numeric and status pills. Matches `xs`.
    static let pillVerticalPadding: CGFloat = xs

    /// Layout hairline used by existing card chrome (`lineWidth: 1`).
    /// Prefer `hairlineDividerHeight(displayScale:)` when drawing a true
    /// device-pixel divider (`1 / displayScale`).
    static let hairlineDividerHeight: CGFloat = 1

    /// One device pixel at the given display scale. Falls back to `1` when
    /// the scale is missing or non-positive.
    static func hairlineDividerHeight(displayScale: CGFloat) -> CGFloat {
        guard displayScale > 0 else { return hairlineDividerHeight }
        return 1 / displayScale
    }

    /// Ordered scale used by tests and documentation.
    static let scale: [CGFloat] = [xxs, xs, sm, md, lg, xl, xxl]
}

/// Named Dynamic Type hierarchy. Fonts use text styles so they scale with
/// the user's preferred content size. Numeric styles use tabular figures.
enum CarbideTypography {
    /// Hero metric: readiness score, session volume, rest timer.
    static let heroMetric: Font = .system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit()
    /// Top-of-screen title.
    static let screenTitle: Font = .largeTitle.weight(.bold)
    /// Section header above a group of rows or cards.
    static let sectionHeader: Font = .headline
    /// Primary label on a list or settings row.
    static let rowTitle: Font = .body.weight(.semibold)
    /// Default reading text.
    static let body: Font = .body
    /// Secondary supporting text.
    static let caption: Font = .caption
    /// Weights, reps, timers, and percentages in compact pills.
    static let tabularNumericPill: Font = .body.weight(.semibold).monospacedDigit()
}

/// Continuous-corner radii aligned with existing Carbide chrome.
/// `carbideCardChrome` defaults to 16pt; `.carbideProminent` uses 14pt.
enum CarbideRadius {
    /// Compact status and count badges.
    static let badge: CGFloat = 8
    /// Text fields and compact inputs.
    static let input: CGFloat = 12
    /// Nested or dense cards.
    static let cardCompact: CGFloat = 12
    /// Filled primary buttons. Matches `CarbideProminentButtonStyle`.
    static let button: CGFloat = 14
    /// Standard cards. Matches `carbideCardChrome` default.
    static let card: CGFloat = 16
    /// Sheets and large grouped containers.
    static let sheet: CGFloat = 20
    /// Numeric fallback for pill-shaped chrome. Prefer `Capsule()` for true pills.
    static let pill: CGFloat = 20

    static let all: [CGFloat] = [badge, input, cardCompact, button, card, sheet, pill]
}

/// Apple HIG minimum tap target. Visual chrome may stay smaller; the hit
/// area must still reach `minimum` × `minimum` points.
///
/// Apply hit-target helpers to the tappable content: a `Button` or `Menu`
/// label, or a view that owns the gesture. A `Button` hit-tests its label,
/// so wrapping the `Button` itself can enlarge layout without enlarging
/// the action area.
enum CarbideHitTarget {
    static let minimum: CGFloat = 44
}

private struct CarbideMinHitTargetModifier: ViewModifier {
    var minimum: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(minWidth: minimum, minHeight: minimum)
            .contentShape(Rectangle())
    }
}

/// Expands `configuration.label` to the 44pt hit target. Use this when the
/// button has no other custom style. If the button already uses `.plain`,
/// `.bordered`, or `.carbideProminent`, apply `.carbideTapTarget()` inside
/// the label so that style stays intact.
struct CarbideHitTargetButtonStyle: ButtonStyle {
    var minimum: CGFloat = CarbideHitTarget.minimum

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(CarbideMinHitTargetModifier(minimum: minimum))
    }
}

extension ButtonStyle where Self == CarbideHitTargetButtonStyle {
    static var carbideHitTarget: CarbideHitTargetButtonStyle { CarbideHitTargetButtonStyle() }
}

extension View {
    /// Expand the hit area to at least `minimum` × `minimum` points without
    /// changing the view's drawn chrome. Apply this to the `Button` or
    /// `Menu` label, or to a gesture-owning view — not to the `Button`
    /// wrapper. Pair with the control's own padding.
    func carbideMinHitTarget(_ minimum: CGFloat = CarbideHitTarget.minimum) -> some View {
        modifier(CarbideMinHitTargetModifier(minimum: minimum))
    }

    /// Apple HIG 44×44pt tap target. Equivalent to `carbideMinHitTarget()`.
    /// Apply inside `Button` / `Menu` labels so the expanded area activates
    /// the control.
    func carbideTapTarget() -> some View {
        carbideMinHitTarget()
    }

    func carbideHeroMetric() -> some View {
        font(CarbideTypography.heroMetric)
    }

    func carbideScreenTitle() -> some View {
        font(CarbideTypography.screenTitle)
    }

    func carbideSectionHeader() -> some View {
        font(CarbideTypography.sectionHeader)
    }

    func carbideRowTitle() -> some View {
        font(CarbideTypography.rowTitle)
    }

    func carbideBody() -> some View {
        font(CarbideTypography.body)
    }

    func carbideCaption() -> some View {
        font(CarbideTypography.caption)
    }

    func carbideTabularNumericPill() -> some View {
        font(CarbideTypography.tabularNumericPill)
    }
}
