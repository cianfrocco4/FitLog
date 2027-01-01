import SwiftUI

struct WatchIdleView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("CARBIDE")
                .font(.caption2.weight(.semibold))
                .tracking(2)
                .foregroundStyle(CarbideWatchPalette.steel)
            Text("Start a workout on your iPhone")
                .font(.caption)
                .foregroundStyle(CarbideWatchPalette.titanium)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("watch.idle")
        }
    }
}