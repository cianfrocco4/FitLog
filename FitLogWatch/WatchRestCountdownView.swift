import CarbideWatchSync
import SwiftUI
import WatchKit

struct WatchRestCountdownView: View {
    @Bindable var controller: WatchSessionController
    let showsUnreachableBanner: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hapticPolicy = WatchRestHapticPolicy()
    @State private var restTotalSeconds: Int = 90

    private var ringSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 64 : 112
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = secondsRemaining(at: context.date)
            ScrollView {
                VStack(spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 6) {
                    if showsUnreachableBanner {
                        WatchUnreachableBanner(pendingCount: controller.pendingSyncCount)
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text("Rest")
                            .font(.caption)
                            .foregroundStyle(CarbideWatchPalette.steel)
                    }
                    ZStack {
                        Circle()
                            .stroke(CarbideWatchPalette.hairline, lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: ringProgress(remaining: remaining))
                            .stroke(CarbideWatchPalette.ice, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(WatchRestCountdownFormat.label(secondsRemaining: remaining))
                            .font(.title2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(CarbideWatchPalette.titanium)
                            .minimumScaleFactor(0.45)
                            .lineLimit(1)
                            .accessibilityIdentifier("watch.restCountdown")
                    }
                    .frame(width: ringSize, height: ringSize)
                    Text(controller.displaySnapshot.exerciseName)
                        .font(.caption2)
                        .foregroundStyle(CarbideWatchPalette.steel)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let status = WatchLogAckUI.statusMessage(for: controller.logAckUIState) {
                        Text(status)
                            .font(.caption2)
                            .foregroundStyle(CarbideWatchPalette.ice)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("watch.logStatus")
                    }
                    Text("Tap to skip rest")
                        .font(.caption2)
                        .foregroundStyle(CarbideWatchPalette.steel)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("watch.restSkipHint")
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 2)
                .padding(.bottom, 4)
            }
            .scrollIndicators(.hidden)
            .contentShape(Rectangle())
            .onTapGesture {
                controller.completeRestLocally()
            }
            .onChange(of: remaining) { _, newValue in
                fireHaptics(for: newValue)
                if newValue <= 0 {
                    controller.completeRestLocally()
                }
            }
            .onAppear {
                let initial = secondsRemaining(at: Date())
                restTotalSeconds = max(1, initial)
                hapticPolicy.reset()
                fireHaptics(for: initial)
            }
        }
    }

    private func secondsRemaining(at date: Date) -> Int {
        guard let endsAt = controller.displaySnapshot.restEndsAt else { return 0 }
        return max(0, Int(ceil(endsAt.timeIntervalSince(date))))
    }

    private func ringProgress(remaining: Int) -> CGFloat {
        guard restTotalSeconds > 0 else { return 0 }
        return CGFloat(min(1, max(0, Double(remaining) / Double(restTotalSeconds))))
    }

    private func fireHaptics(for seconds: Int) {
        for event in hapticPolicy.events(whenSecondsRemaining: seconds) {
            switch event {
            case .warningAtThreeSeconds:
                WKInterfaceDevice.current().play(.notification)
            case .completedAtZero:
                WKInterfaceDevice.current().play(.success)
            }
        }
    }
}
