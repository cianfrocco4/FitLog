//
//  PlanTabSpotlightProbe.swift
//  FitLog
//
//  Measures the live Plan tab item so the first-run coachmark can cut out the
//  real tab bar on iOS 18 and the floating iOS 26 platter.
//  UIKit is required here: SwiftUI TabView does not publish tab item frames.
//

import SwiftUI
import UIKit

struct PlanTabSpotlightProbe: View {
    var body: some View {
        GeometryReader { geo in
            let canvas = geo.size
            let namedOrigin = geo.frame(in: .named(SpotlightCoordinateSpace.name))
            PlanTabSpotlightProbeReader(
                canvas: canvas,
                namedOrigin: namedOrigin.origin,
                safeAreaBottom: resolvedSafeAreaBottom(from: geo)
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func resolvedSafeAreaBottom(from geo: GeometryProxy) -> CGFloat {
        if geo.safeAreaInsets.bottom > 0 {
            return geo.safeAreaInsets.bottom
        }
        return PlanTabBarMeasurer.keyWindowSafeAreaBottom()
    }
}

private struct PlanTabSpotlightProbeReader: View {
    let canvas: CGSize
    let namedOrigin: CGPoint
    let safeAreaBottom: CGFloat

    @State private var measuredPlanFrame: CGRect?

    var body: some View {
        let fallback = PlanTabSpotlightGeometry.estimatedPlanItemRect(
            canvas: canvas,
            safeAreaBottom: safeAreaBottom,
            usesFloatingTabBar: Self.usesFloatingTabBar
        )
        let raw = measuredPlanFrame ?? fallback
        let clamped = PlanTabSpotlightGeometry.clampHole(
            raw,
            canvas: canvas,
            safeAreaBottom: safeAreaBottom
        )
        let local = (!clamped.isNull && clamped.width > 8 && clamped.height > 8) ? clamped : fallback
        let named = local.offsetBy(dx: namedOrigin.x, dy: namedOrigin.y)

        PlanTabBarFrameReader { frameInProbe in
            measuredPlanFrame = frameInProbe
        }
        .preference(
            key: SpotlightAnchorPreferenceKey.self,
            value: [SpotlightTarget.planTab: named]
        )
    }

    private static var usesFloatingTabBar: Bool {
        if #available(iOS 26, *) {
            return true
        }
        return false
    }
}

private struct PlanTabBarFrameReader: UIViewRepresentable {
    var onFrame: (CGRect?) -> Void

    func makeUIView(context: Context) -> PlanTabBarProbeView {
        let view = PlanTabBarProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onFrame = onFrame
        return view
    }

    func updateUIView(_ uiView: PlanTabBarProbeView, context: Context) {
        uiView.onFrame = onFrame
        uiView.reportFrame()
    }
}

private final class PlanTabBarProbeView: UIView {
    var onFrame: ((CGRect?) -> Void)?
    private var lastReported: CGRect?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        reportFrame()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        reportFrame()
    }

    func reportFrame() {
        guard window != nil, bounds.width > 1, bounds.height > 1 else { return }
        let frame = PlanTabBarMeasurer.planItemFrame(convertedTo: self)
        guard frame != lastReported else { return }
        lastReported = frame
        let callback = onFrame
        DispatchQueue.main.async {
            callback?(frame)
        }
    }
}

@MainActor
enum PlanTabBarMeasurer {
    static func keyWindowSafeAreaBottom() -> CGFloat {
        keyWindow()?.safeAreaInsets.bottom ?? 0
    }

    static func keyWindowSafeAreaTop() -> CGFloat {
        keyWindow()?.safeAreaInsets.top ?? 0
    }

    /// Plan tab item frame in `view` coordinates, or `nil` until the tab bar lays out.
    static func planItemFrame(convertedTo view: UIView) -> CGRect? {
        guard let window = view.window ?? keyWindow() else { return nil }
        guard let tabBar = findTabBar(in: window) else { return nil }
        guard tabBar.bounds.width > 8, tabBar.bounds.height > 8, !tabBar.isHidden else { return nil }

        let windowRect: CGRect
        if let item = planItemView(in: tabBar) {
            windowRect = item.convert(item.bounds, to: window)
        } else if let platter = platterView(in: tabBar) {
            windowRect = PlanTabSpotlightGeometry.planItemRect(inTabBar: platter.convert(platter.bounds, to: window))
        } else {
            windowRect = PlanTabSpotlightGeometry.planItemRect(inTabBar: tabBar.convert(tabBar.bounds, to: window))
        }

        guard windowRect.width > 8, windowRect.height > 8 else { return nil }
        return view.convert(windowRect, from: window)
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let key = scene.keyWindow { return key }
            if let first = scene.windows.first { return first }
        }
        return nil
    }

    private static func findTabBar(in view: UIView) -> UITabBar? {
        if let bar = view as? UITabBar, !bar.isHidden, bar.alpha > 0.01 {
            return bar
        }
        for subview in view.subviews {
            if let bar = findTabBar(in: subview) {
                return bar
            }
        }
        return nil
    }

    private static func planItemView(in tabBar: UITabBar) -> UIView? {
        var labeled: [UIView] = []
        collectPlanLabeledViews(in: tabBar, into: &labeled)
        if let match = bestVisibleItem(from: labeled) {
            return match
        }

        var buttons: [UIView] = []
        collectItemButtons(in: tabBar, into: &buttons)
        if buttons.isEmpty {
            collectControls(in: tabBar, into: &buttons)
            if let itemCount = tabBar.items?.count, buttons.count != itemCount {
                buttons = []
            }
        }

        let ordered = buttons.sorted { windowMinX($0) < windowMinX($1) }
        guard ordered.indices.contains(PlanTabSpotlightGeometry.planTabIndex) else { return nil }
        return ordered[PlanTabSpotlightGeometry.planTabIndex]
    }

    private static func collectPlanLabeledViews(in view: UIView, into out: inout [UIView]) {
        if isPlanAccessibilityLabel(view.accessibilityLabel), view.bounds.width > 8, view.bounds.height > 8 {
            out.append(view)
        }
        for subview in view.subviews where !subview.isHidden {
            collectPlanLabeledViews(in: subview, into: &out)
        }
    }

    private static func isPlanAccessibilityLabel(_ label: String?) -> Bool {
        guard let label, !label.isEmpty else { return false }
        if label == "Plan" { return true }
        return label.hasPrefix("Plan,") || label.hasPrefix("Plan ")
    }

    private static func bestVisibleItem(from views: [UIView]) -> UIView? {
        let visible = views.filter { view in
            view.window != nil && view.alpha > 0.01 && !view.isHidden && view.bounds.width > 8
        }
        let screenWidth = visible.first?.window?.bounds.width ?? 0
        let itemSized = visible.filter { view in
            screenWidth <= 0 || view.bounds.width < screenWidth * 0.4
        }
        let candidates = itemSized.isEmpty ? visible : itemSized
        // Prefer the tab item itself over a nested title label.
        return candidates.max { lhs, rhs in
            (lhs.bounds.width * lhs.bounds.height) < (rhs.bounds.width * rhs.bounds.height)
        }
    }

    /// Classic `UITabBarButton` or iOS 26 `_UITabButton`. Skip the selection lens copy.
    private static func collectItemButtons(in view: UIView, into out: inout [UIView]) {
        for subview in view.subviews {
            let name = String(describing: type(of: subview))
            if name.contains("Lens") { continue }
            if name.contains("TabBarButton") || name.contains("TabButton") {
                let midX = windowMidX(subview)
                let duplicate = out.contains { abs(windowMidX($0) - midX) < 2 }
                if !duplicate { out.append(subview) }
            } else {
                collectItemButtons(in: subview, into: &out)
            }
        }
    }

    private static func collectControls(in view: UIView, into out: inout [UIView]) {
        for subview in view.subviews {
            if subview.isHidden || subview.bounds.width <= 0 { continue }
            if String(describing: type(of: subview)).contains("Lens") { continue }
            if subview is UIControl {
                let midX = windowMidX(subview)
                let duplicate = out.contains { abs(windowMidX($0) - midX) < 2 }
                if !duplicate { out.append(subview) }
                continue
            }
            collectControls(in: subview, into: &out)
        }
    }

    private static func platterView(in view: UIView) -> UIView? {
        for subview in view.subviews {
            if subview.isHidden { continue }
            if String(describing: type(of: subview)).contains("Platter"),
               subview.bounds.width > 8,
               subview.bounds.height > 8 {
                return subview
            }
            if let found = platterView(in: subview) {
                return found
            }
        }
        return nil
    }

    private static func windowMinX(_ view: UIView) -> CGFloat {
        view.convert(view.bounds, to: nil).minX
    }

    private static func windowMidX(_ view: UIView) -> CGFloat {
        view.convert(view.bounds, to: nil).midX
    }
}
