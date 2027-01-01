import SwiftUI

struct WatchUnreachableBanner: View {
    let pendingCount: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "iphone.slash")
                .font(.caption2)
            Text("iPhone unreachable · \(pendingCount) pending")
                .font(.caption2)
                .lineLimit(1)
        }
        .foregroundStyle(CarbideWatchPalette.steel)
        .accessibilityIdentifier("watch.unreachableBanner")
    }
}