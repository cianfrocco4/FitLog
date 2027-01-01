import CarbideWatchSync
import SwiftUI
import WatchKit

struct WatchLogConfirmationView: View {
    @Bindable var controller: WatchSessionController

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(CarbideWatchPalette.emerald)
            Text("Set logged")
                .font(.headline)
                .foregroundStyle(CarbideWatchPalette.titanium)
            Text(summary)
                .font(.caption.monospacedDigit())
                .foregroundStyle(CarbideWatchPalette.steel)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.logConfirmation")
        }
        .onAppear {
            WKInterfaceDevice.current().play(.success)
            guard !FitLogWatchUITestLaunch.freezesLogConfirmation else { return }
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                controller.dismissLogConfirmation()
            }
        }
    }

    private var summary: String {
        let weight = WatchCrownMath.formatWeight(controller.editableWeight)
        return "\(weight) \(controller.snapshot.weightUnit.rawValue) × \(controller.editableReps)"
    }
}