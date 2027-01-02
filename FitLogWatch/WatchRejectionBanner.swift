import SwiftUI

struct WatchRejectionBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        Button {
            onDismiss()
        } label: {
            Text(message)
                .font(.caption2)
                .foregroundStyle(CarbideWatchPalette.titanium)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(CarbideWatchPalette.card)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(CarbideWatchPalette.coral, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("watch.logRejection")
    }
}