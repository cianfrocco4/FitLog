import CarbideWatchSync
import SwiftUI

struct WatchRootView: View {
    @Bindable var controller: WatchSessionController

    var body: some View {
        let phase = WatchWorkoutScreenSelector.displayPhase(
            snapshot: controller.snapshot,
            isReachable: controller.isReachable,
            pendingSyncCount: controller.pendingSyncCount,
            showingLogConfirmation: controller.showingLogConfirmation,
            now: Date()
        )
        Group {
            switch phase {
            case .idleNoWorkout:
                WatchIdleView()
            case .activeSet(let banner):
                WatchCurrentSetView(controller: controller, showsUnreachableBanner: banner)
            case .restCountdown(let banner):
                WatchRestCountdownView(controller: controller, showsUnreachableBanner: banner)
            case .logConfirmation:
                WatchLogConfirmationView(controller: controller)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CarbideWatchPalette.canvas)
        .onAppear {
            controller.syncEditableFromSnapshotIfNeeded()
        }
    }
}