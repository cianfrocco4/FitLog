import CarbideWatchSync
import SwiftUI

struct WatchRootView: View {
    @Bindable var controller: WatchSessionController

    var body: some View {
        VStack(spacing: 8) {
            if controller.snapshot.isActive {
                Text(controller.snapshot.exerciseName)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("watch.exerciseName")
                Text("Set \(controller.snapshot.setIndex) of \(controller.snapshot.totalSets)")
                    .font(.caption)
                    .accessibilityIdentifier("watch.setProgress")
                Text(weightRepsLabel)
                    .font(.title3.monospacedDigit())
                    .accessibilityIdentifier("watch.prefill")
                Button("Log Set") {
                    controller.logCurrentSet()
                }
                .disabled(
                    controller.isLogging
                        || controller.snapshot.setIndex < 1
                        || controller.snapshot.prefillReps <= 0
                )
                .accessibilityIdentifier("watch.logSet")
            } else {
                Text("Carbide")
                    .font(.headline)
                Text("Start a workout on iPhone")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("watch.idle")
            }
        }
        .padding()
    }

    private var weightRepsLabel: String {
        let weight = controller.snapshot.prefillWeight
        let formatted = weight == floor(weight) ? String(Int(weight)) : String(format: "%.1f", weight)
        return "\(formatted) \(controller.snapshot.weightUnit.rawValue) × \(controller.snapshot.prefillReps)"
    }
}
