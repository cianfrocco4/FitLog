//
//  SpotlightOverlay.swift
//  FitLog
//
//  Dimmed cutout tour that highlights real Home / tab chrome after onboarding.
//

import SwiftUI

enum SpotlightCoordinateSpace {
    static let name = "fitlogSpotlightRoot"
}

struct SpotlightAnchorPreferenceKey: PreferenceKey {
    static var defaultValue: [SpotlightTarget: CGRect] = [:]

    static func reduce(
        value: inout [SpotlightTarget: CGRect],
        nextValue: () -> [SpotlightTarget: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct SpotlightAnchorModifier: ViewModifier {
    let target: SpotlightTarget

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: SpotlightAnchorPreferenceKey.self,
                    value: [target: geo.frame(in: .named(SpotlightCoordinateSpace.name))]
                )
            }
        }
    }
}

extension View {
    func spotlightAnchor(_ target: SpotlightTarget) -> some View {
        modifier(SpotlightAnchorModifier(target: target))
    }
}

struct SpotlightOverlay: View {
    let controller: SpotlightTourController
    let anchors: [SpotlightTarget: CGRect]
    var onFinished: () -> Void

    @State private var missingSkipSerial = 0
    @AccessibilityFocusState private var tooltipFocused: Bool

    var body: some View {
        GeometryReader { safeGeo in
            let safeTop = resolvedSafeInset(safeGeo.safeAreaInsets.top, fallback: PlanTabBarMeasurer.keyWindowSafeAreaTop())
            let safeBottom = resolvedSafeInset(safeGeo.safeAreaInsets.bottom, fallback: PlanTabBarMeasurer.keyWindowSafeAreaBottom())
            GeometryReader { geo in
                let hole = resolvedHole(
                    in: geo.size,
                    safeAreaTop: safeTop,
                    safeAreaBottom: safeBottom
                )
                ZStack(alignment: .top) {
                    SpotlightCutoutShape(hole: hole)
                        .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                        .ignoresSafeArea()
                        .accessibilityHidden(true)

                    if let step = controller.currentStep {
                        tooltip(
                            for: step,
                            hole: hole,
                            canvas: geo.size,
                            safeAreaTop: safeTop,
                            safeAreaBottom: safeBottom
                        )
                        .padding(.horizontal, 20)
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityFocused($tooltipFocused)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .ignoresSafeArea()
        }
        .onChange(of: controller.currentIndex) { _, _ in
            scheduleSkipIfMissing()
            tooltipFocused = true
        }
        .onChange(of: anchors) { _, _ in
            scheduleSkipIfMissing()
        }
        .onAppear {
            scheduleSkipIfMissing()
            tooltipFocused = true
        }
    }

    private func resolvedSafeInset(_ value: CGFloat, fallback: CGFloat) -> CGFloat {
        value > 0 ? value : fallback
    }

    private func resolvedHole(
        in canvas: CGSize,
        safeAreaTop: CGFloat,
        safeAreaBottom: CGFloat
    ) -> CGRect? {
        guard let step = controller.currentStep else { return nil }
        guard let raw = resolvedFrame(for: step.target) else { return nil }
        let padded = PlanTabSpotlightGeometry.paddedHole(around: raw)
        let clamped = PlanTabSpotlightGeometry.clampHole(
            padded,
            canvas: canvas,
            safeAreaTop: safeAreaTop,
            safeAreaBottom: safeAreaBottom
        )
        guard !clamped.isNull, clamped.width > 1, clamped.height > 1 else { return nil }
        return clamped
    }

    private func resolvedFrame(for target: SpotlightTarget) -> CGRect? {
        if let rect = anchors[target], rect.width > 8, rect.height > 8 {
            return rect
        }
        if let fallback = target.fallback {
            return resolvedFrame(for: fallback)
        }
        return nil
    }

    private func scheduleSkipIfMissing() {
        missingSkipSerial += 1
        let serial = missingSkipSerial
        let index = controller.currentIndex
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard serial == missingSkipSerial else { return }
            guard controller.isActive, controller.currentIndex == index else { return }
            if resolvedFrame(for: controller.currentStep?.target ?? .firstRunHero) == nil {
                controller.skipMissingCurrentStep()
            }
        }
    }

    @ViewBuilder
    private func tooltip(
        for step: SpotlightTourStep,
        hole: CGRect?,
        canvas: CGSize,
        safeAreaTop: CGFloat,
        safeAreaBottom: CGFloat
    ) -> some View {
        let placeBelow: Bool = {
            guard let hole else { return true }
            return hole.midY < canvas.height * 0.42
        }()
        let topInset = max(56, safeAreaTop + 12)
        let bottomInset = PlanTabSpotlightGeometry.tooltipBottomInset(safeAreaBottom: safeAreaBottom)

        VStack(spacing: 0) {
            if placeBelow {
                Spacer(minLength: hole.map { $0.maxY + PlanTabSpotlightGeometry.calloutGap } ?? 120)
            } else {
                Spacer(minLength: topInset)
            }

            tooltipCard(for: step)

            if placeBelow {
                Spacer(minLength: bottomInset)
            } else if let hole {
                Spacer(minLength: max(bottomInset, canvas.height - hole.minY + PlanTabSpotlightGeometry.calloutGap))
            } else {
                Spacer(minLength: bottomInset)
            }
        }
    }

    private func tooltipCard(for step: SpotlightTourStep) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(step.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Text(step.body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Skip") {
                    controller.skip()
                    onFinished()
                }
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("spotlight.skip")
                .accessibilityLabel("Skip")
                .accessibilityHint("Dismisses the first-run tour")
                .accessibilityAddTraits(.isButton)

                Spacer(minLength: 0)

                Button(controller.isLastStep ? "Got it" : "Next") {
                    let finishing = controller.isLastStep
                    controller.advance()
                    if finishing { onFinished() }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(controller.isLastStep ? "spotlight.gotIt" : "spotlight.next")
                .accessibilityHint(
                    controller.isLastStep
                        ? "Finishes the first-run tour"
                        : "Shows the next tip"
                )
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(step.title). \(step.body)")
    }
}

private struct SpotlightCutoutShape: Shape {
    var hole: CGRect?

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        if let hole, hole.width > 1, hole.height > 1 {
            path.addRoundedRect(
                in: hole,
                cornerSize: CGSize(width: 16, height: 16)
            )
        }
        return path
    }
}

#Preview("Spotlight tooltip") {
    let controller = SpotlightTourController()
    return ZStack {
        Color.gray.opacity(0.3)
        SpotlightOverlay(
            controller: controller,
            anchors: [
                .firstRunHero: CGRect(x: 20, y: 140, width: 320, height: 220)
            ],
            onFinished: {}
        )
    }
    .onAppear {
        controller.start(kind: .explore, alreadyCompleted: false, workoutInProgress: false)
    }
}

#Preview("Plan tab hole") {
    let controller = SpotlightTourController()
    let canvas = CGSize(width: 393, height: 852)
    let plan = PlanTabSpotlightGeometry.estimatedFloatingPlanItemRect(
        canvas: canvas,
        safeAreaBottom: 34
    )
    return ZStack {
        Color.gray.opacity(0.3)
        SpotlightOverlay(
            controller: controller,
            anchors: [
                .planTab: plan
            ],
            onFinished: {}
        )
    }
    .onAppear {
        controller.start(kind: .afterProgram, alreadyCompleted: false, workoutInProgress: false)
        controller.advance()
        controller.advance()
    }
}
