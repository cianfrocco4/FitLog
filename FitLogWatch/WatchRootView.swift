import CarbideWatchSync
import SwiftUI

struct WatchRootView: View {
    @Bindable var controller: WatchSessionController

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let phase = WatchWorkoutScreenSelector.displayPhase(
                snapshot: controller.displaySnapshot,
                isReachable: controller.isReachable,
                pendingSyncCount: controller.pendingSyncCount,
                logAckUIState: controller.logAckUIState,
                now: context.date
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
            .overlay(alignment: .top) {
                if let rejection = controller.logRejectionMessage {
                    WatchRejectionBanner(message: rejection) {
                        controller.dismissRejectionBanner()
                    }
                    .padding(.top, 4)
                    .padding(.horizontal, 4)
                }
            }
            .background(CarbideWatchPalette.canvas)
            .onAppear {
                controller.syncEditableFromSnapshotIfNeeded()
            }
        }
    }
}