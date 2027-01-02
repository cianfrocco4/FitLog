import CarbideWatchSync
import SwiftUI

struct WatchCurrentSetView: View {
    @Bindable var controller: WatchSessionController
    let showsUnreachableBanner: Bool
    var showsWaitingReason: Bool = true
    @FocusState private var isCrownInputFocused: Bool
    @State private var crownAccumulator: Double = 0
    @State private var isNormalizingCrown = false

    private let logStatusAnchor = "watch.logStatusAnchor"
    private let logReasonAnchor = "watch.logReasonAnchor"

    var body: some View {
        let presentation = WatchSetLoggingUI.activeSetPresentation(for: controller.displaySnapshot)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 6) {
                    if showsUnreachableBanner {
                        WatchUnreachableBanner(pendingCount: controller.pendingSyncCount)
                    }
                    if showsWaitingReason, let waiting = controller.waitingForPhoneReason, !controller.isReachable {
                        Text(waiting)
                            .font(.caption2)
                            .foregroundStyle(CarbideWatchPalette.amber)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("watch.waitingForPhone")
                    }
                    if presentation == .cardioOnPhone {
                        cardioOnPhoneBody
                    } else {
                        strengthSetBody
                        logStatusText
                        logSetButton
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 2)
                .padding(.bottom, 4)
            }
            .scrollIndicators(.hidden)
            .onChange(of: controller.logAckUIState) { _, _ in
                scrollToVisibleStatus(proxy)
            }
            .onChange(of: controller.editableReps) { _, _ in
                scrollToVisibleStatus(proxy)
            }
            .onAppear {
                scrollToVisibleStatus(proxy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusable(presentation == .strengthLogging)
        .focused($isCrownInputFocused)
        .digitalCrownRotation(
            $crownAccumulator,
            from: -100,
            through: 100,
            by: 1,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onChange(of: crownAccumulator) { old, new in
            if isNormalizingCrown {
                isNormalizingCrown = false
                return
            }
            guard presentation == .strengthLogging, controller.focusedField != nil else {
                crownAccumulator = 0
                return
            }
            let delta = new - old
            guard delta != 0 else { return }
            controller.applyCrownDelta(delta)
            isNormalizingCrown = true
            crownAccumulator = 0
        }
        .onAppear {
            controller.syncEditableFromSnapshotIfNeeded()
            if FitLogWatchUITestLaunch.usesDemoSnapshot, presentation == .strengthLogging {
                isCrownInputFocused = true
                if controller.focusedField == nil {
                    controller.focusedField = .weight
                }
            }
        }
    }

    private var cardioOnPhoneBody: some View {
        VStack(spacing: 8) {
            Text(controller.displaySnapshot.exerciseName)
                .font(.headline)
                .foregroundStyle(CarbideWatchPalette.titanium)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.exerciseName")
            Text("Log cardio on iPhone")
                .font(.caption)
                .foregroundStyle(CarbideWatchPalette.steel)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.cardioOnPhone")
        }
    }

    private var strengthSetBody: some View {
        VStack(spacing: 6) {
            Text(controller.displaySnapshot.exerciseName)
                .font(.headline)
                .foregroundStyle(CarbideWatchPalette.titanium)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.exerciseName")
            Text("Set \(controller.displaySnapshot.setIndex) of \(controller.displaySnapshot.totalSets)")
                .font(.caption)
                .foregroundStyle(CarbideWatchPalette.steel)
                .accessibilityIdentifier("watch.setProgress")

            HStack(spacing: 8) {
                valueButton(
                    field: .weight,
                    title: "Weight",
                    value: "\(WatchCrownMath.formatWeight(controller.editableWeight)) \(controller.editableWeightUnit.rawValue)"
                )
                valueButton(
                    field: .reps,
                    title: "Reps",
                    value: "\(controller.editableReps)"
                )
            }

            if let disabledReason = WatchSetLoggingUI.logSetDisabledReason(
                snapshot: controller.displaySnapshot,
                editableReps: controller.editableReps,
                isLogging: controller.isLogging,
                hasPendingCommandForCurrentSet: controller.hasPendingCommandForCurrentSet(),
                logAckUIState: controller.logAckUIState,
                isReachable: controller.isReachable
            ), disabledReason != WatchLogAckUI.statusMessage(for: controller.logAckUIState) {
                Text(disabledReason)
                    .font(.caption2)
                    .foregroundStyle(CarbideWatchPalette.amber)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("watch.logSetDisabledReason")
                    .id(logReasonAnchor)
            }
        }
    }

    @ViewBuilder
    private var logStatusText: some View {
        if let status = WatchLogAckUI.statusMessage(for: controller.logAckUIState) {
            Text(status)
                .font(.caption2)
                .foregroundStyle(CarbideWatchPalette.ice)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("watch.logStatus")
                .id(logStatusAnchor)
        }
    }

    private var logSetButton: some View {
        Button {
            controller.logCurrentSet()
        } label: {
            Text("Log Set")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.borderedProminent)
        .tint(CarbideWatchPalette.ice)
        .disabled(
            !WatchSetLoggingUI.canLogSet(
                snapshot: controller.displaySnapshot,
                editableReps: controller.editableReps,
                isLogging: controller.isLogging,
                hasPendingCommandForCurrentSet: controller.hasPendingCommandForCurrentSet()
            )
        )
        .accessibilityIdentifier("watch.logSet")
        .padding(.horizontal, 2)
    }

    private func valueButton(field: WatchEditableField, title: String, value: String) -> some View {
        let selected = controller.focusedField == field
        return Button {
            controller.focusedField = field
            isCrownInputFocused = true
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(CarbideWatchPalette.steel)
                Text(value)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(CarbideWatchPalette.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? CarbideWatchPalette.card : CarbideWatchPalette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? CarbideWatchPalette.ice : CarbideWatchPalette.hairline, lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(field == .weight ? "watch.weightField" : "watch.repsField")
        .accessibilityValue(value)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityHint(selected ? "Digital Crown adjusts this value" : "Tap to focus for Crown editing")
        .modifier(WatchUITestCrownAccessibility(field: field, controller: controller, enabled: selected))
    }

    private func scrollToVisibleStatus(_ proxy: ScrollViewProxy) {
        if WatchLogAckUI.statusMessage(for: controller.logAckUIState) != nil {
            proxy.scrollTo(logStatusAnchor, anchor: .center)
        } else if controller.editableReps <= 0 {
            proxy.scrollTo(logReasonAnchor, anchor: .center)
        }
    }
}

/// Maps `XCUIDevice.rotateDigitalCrown` to Crown deltas in UI tests only (not used in Release).
private struct WatchUITestCrownAccessibility: ViewModifier {
    let field: WatchEditableField
    let controller: WatchSessionController
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled, FitLogWatchUITestLaunch.isUITestingProcess {
            content
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        controller.applyCrownDelta(1)
                    case .decrement:
                        controller.applyCrownDelta(-1)
                    @unknown default:
                        break
                    }
                }
        } else {
            content
        }
    }
}
