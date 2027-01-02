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
            if let summary = controller.confirmedLogSummary {
                Text(summary.confirmationLine)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(CarbideWatchPalette.steel)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("watch.logConfirmation")
            }
        }
        .onAppear {
            WKInterfaceDevice.current().play(.success)
        }
        .task(id: controller.logConfirmationGeneration) {
            guard !FitLogWatchUITestLaunch.freezesLogConfirmation else { return }
            let generation = controller.logConfirmationGeneration
            try? await Task.sleep(for: .seconds(1.5))
            guard controller.logConfirmationGeneration == generation else { return }
            controller.dismissLogConfirmation()
        }
    }
}
