import SwiftUI

struct WatchUnreachableBanner: View {
    let pendingCount: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "iphone.slash")
                .font(.caption2)
            Text(pendingCount > 0 ? "iPhone unreachable · \(pendingCount) pending" : "iPhone unreachable")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(CarbideWatchPalette.steel)
        .accessibilityIdentifier("watch.unreachableBanner")
    }
}