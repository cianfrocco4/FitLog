import CarbideWatchSync
import SwiftUI

struct WatchCurrentSetView: View {
    @Bindable var controller: WatchSessionController
    let showsUnreachableBanner: Bool
    @State private var crownAccumulator: Double = 0

    var body: some View {
        VStack(spacing: 6) {
            if showsUnreachableBanner {
                WatchUnreachableBanner(pendingCount: controller.pendingSyncCount)
            }
            Text(controller.snapshot.exerciseName)
                .font(.headline)
                .foregroundStyle(CarbideWatchPalette.titanium)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.exerciseName")
            Text("Set \(controller.snapshot.setIndex) of \(controller.snapshot.totalSets)")
                .font(.caption)
                .foregroundStyle(CarbideWatchPalette.steel)
                .accessibilityIdentifier("watch.setProgress")

            HStack(spacing: 8) {
                valueButton(
                    field: .weight,
                    title: "Weight",
                    value: "\(WatchCrownMath.formatWeight(controller.editableWeight)) \(controller.snapshot.weightUnit.rawValue)"
                )
                valueButton(
                    field: .reps,
                    title: "Reps",
                    value: "\(controller.editableReps)"
                )
            }

            Button {
                controller.logCurrentSet()
            } label: {
                Text("Log Set")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(CarbideWatchPalette.ice)
            .disabled(controller.isLogging || controller.snapshot.setIndex < 1)
            .accessibilityIdentifier("watch.logSet")
        }
        .focusable(true)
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
            guard controller.focusedField != nil else {
                crownAccumulator = 0
                return
            }
            let delta = new - old
            guard delta != 0 else { return }
            controller.applyCrownDelta(delta)
            crownAccumulator = 0
        }
        .onAppear {
            controller.syncEditableFromSnapshotIfNeeded()
        }
    }

    private func valueButton(field: WatchEditableField, title: String, value: String) -> some View {
        let selected = controller.focusedField == field
        return Button {
            controller.focusedField = field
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
            .padding(.vertical, 8)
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
        .accessibilityLabel("\(title) \(value)")
        .accessibilityHint(selected ? "Digital Crown adjusts this value" : "Tap to focus for Crown editing")
    }
}