import CarbideWatchSync
import SwiftUI

struct WatchRootView: View {
    @Bindable var controller: WatchSessionController

    var body: some View {
        Group {
            if case .logConfirmation = displayPhase(now: Date()) {
                WatchLogConfirmationView(controller: controller)
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    phaseContent(displayPhase(now: context.date))
                        .onChange(of: context.date) { _, now in
                            controller.completeRestIfElapsed(now: now)
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if let rejection = controller.logRejectionMessage {
                WatchRejectionBanner(message: rejection) {
                    controller.dismissRejectionBanner()
                }
                .padding(.horizontal, 4)
                .padding(.top, 2)
            }
        }
        .safeAreaPadding(.top)
        .padding(.top, 2)
        .background(CarbideWatchPalette.canvas)
        .onAppear {
            controller.syncEditableFromSnapshotIfNeeded()
        }
    }

    private func displayPhase(now: Date) -> WatchWorkoutDisplayPhase {
        WatchWorkoutScreenSelector.displayPhase(
            snapshot: controller.displaySnapshot,
            isReachable: controller.isReachable,
            pendingSyncCount: controller.pendingSyncCount,
            logAckUIState: controller.logAckUIState,
            now: now,
            restDismissed: controller.restDismissed
        )
    }

    @ViewBuilder
    private func phaseContent(_ phase: WatchWorkoutDisplayPhase) -> some View {
        switch phase {
        case .idleNoWorkout:
            WatchIdleView()
        case .activeSet(let banner):
            WatchCurrentSetView(controller: controller, showsUnreachableBanner: banner)
        case .restCountdown(let banner):
            WatchRestCountdownView(controller: controller, showsUnreachableBanner: banner)
        case .logConfirmation:
            WatchLogConfirmationView(controller: controller)
        case .waitingForPhone(let reason):
            WatchWaitingForPhoneView(controller: controller, reason: reason)
        }
    }
}
