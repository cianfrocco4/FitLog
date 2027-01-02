import CarbideWatchSync
import SwiftUI

struct WatchWaitingForPhoneView: View {
    @Bindable var controller: WatchSessionController
    let reason: String

    var body: some View {
        VStack(spacing: 8) {
            Text(reason)
                .font(.caption)
                .foregroundStyle(CarbideWatchPalette.amber)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("watch.waitingForPhone")
            if controller.displaySnapshot.isActive {
                WatchCurrentSetView(
                    controller: controller,
                    showsUnreachableBanner: true,
                    showsWaitingReason: false
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 4)
    }
}
