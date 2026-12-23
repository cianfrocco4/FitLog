//
//  LimitationReviewCard.swift
//  FitLog
//

import SwiftUI

struct LimitationReviewCard: View {
    let limitation: TrainingLimitation
    var onKeep: (Int) -> Void
    var onPause: () -> Void
    var onResolve: () -> Void
    var onLater: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LimitationCopy.checkInPrompt(region: limitation.region, side: limitation.side))
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            ViewThatFits(in: .horizontal) {
                keepButtons
                VStack(alignment: .leading, spacing: 8) {
                    keepButtons
                }
            }

            HStack(spacing: 8) {
                Button("Pause", action: onPause)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Pause \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation")
                    .accessibilityHint("Stops matching this limitation until you resume it")
                    .accessibilityAddTraits(.isButton)

                Button("Mark resolved", action: onResolve)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Mark \(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)) limitation resolved")
                    .accessibilityHint("Moves this limitation to Resolved")
                    .accessibilityAddTraits(.isButton)

                Button("Later", action: onLater)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Remind me later")
                    .accessibilityHint("Snoozes this check-in for 7 days")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: 0.5)
        )
        .accessibilityElement(children: .contain)
    }

    private var keepButtons: some View {
        HStack(spacing: 8) {
            keepButton(weeks: 2)
            keepButton(weeks: 4)
            keepButton(weeks: 8)
        }
    }

    private func keepButton(weeks: Int) -> some View {
        Button("Keep \(weeks)w") {
            onKeep(weeks)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityLabel("Keep for \(weeks) weeks")
        .accessibilityHint("Keeps this limitation active and schedules the next check-in")
        .accessibilityAddTraits(.isButton)
    }
}

#if DEBUG
#Preview("Review card") {
    LimitationReviewCard(
        limitation: TrainingLimitation(region: .shoulder, mode: .avoid),
        onKeep: { _ in },
        onPause: {},
        onResolve: {},
        onLater: {}
    )
    .padding()
}

#Preview("Review card dark") {
    LimitationReviewCard(
        limitation: TrainingLimitation(region: .knee, mode: .modifyCapLoad),
        onKeep: { _ in },
        onPause: {},
        onResolve: {},
        onLater: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}
#endif
