//
//  InjuryLimitationAdvisoryNoticeView.swift
//  FitLog
//
//  Compact Robinhood hairline advisory. Never blocks starting a workout.
//

import SwiftUI

struct InjuryLimitationAdvisoryNoticeView: View {
    let advisories: [InjuryLimitationAdvisory]
    var removalWarnings: [String] = []
    var onSwap: ((InjuryLimitationAdvisory) -> Void)? = nil
    var onManage: (() -> Void)? = nil

    var body: some View {
        if !advisories.isEmpty || !removalWarnings.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                hairline
                VStack(alignment: .leading, spacing: 8) {
                    Text(headline)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.caution)
                    ForEach(Array(removalWarnings.enumerated()), id: \.offset) { _, warning in
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Array(advisories.enumerated()), id: \.offset) { _, advisory in
                        advisoryRow(advisory)
                    }
                    Text(InjuryLimitationCopy.advisoryFooter)
                        .font(.caption2)
                        .foregroundStyle(FitlogPalette.secondaryText)
                    if let onManage {
                        Button("Edit limitations", action: onManage)
                            .font(.caption.weight(.semibold))
                            .accessibilityLabel("Edit limitations")
                            .accessibilityHint(InjuryLimitationCopy.chipHint)
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .padding(.vertical, 10)
                hairline
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(accessibilitySummary)
            .accessibilityHint(InjuryLimitationCopy.advisoryFooter)
        }
    }

    private var headline: String {
        if !removalWarnings.isEmpty {
            return "Avoid exercises removed"
        }
        return advisories.contains { if case .avoid = $0.decision { return true }; return false }
            ? "Limitation conflict"
            : "Modify / Lighten"
    }

    private var accessibilitySummary: String {
        let names = (removalWarnings + advisories.map(\.exerciseName)).joined(separator: ", ")
        return "\(headline). \(names). \(InjuryLimitationCopy.advisoryFooter)"
    }

    @ViewBuilder
    private func advisoryRow(_ advisory: InjuryLimitationAdvisory) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(advisory.exerciseName)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(detail(for: advisory))
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if case .avoid = advisory.decision {
                if advisory.showsSwap, let onSwap {
                    let swapTitle = advisory.substitutionName.map { "Swap to \($0)" } ?? "Swap"
                    Button(swapTitle) {
                        onSwap(advisory)
                    }
                    .font(.caption.weight(.semibold))
                    .accessibilityLabel("Swap \(advisory.exerciseName)")
                    .accessibilityHint("Replaces the suggested exercise. Starting the workout is still available.")
                    .accessibilityAddTraits(.isButton)
                } else if let message = advisory.unavailableSwapMessage, !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityLabel("\(message) \(advisory.exerciseName)")
                }
            }
        }
    }

    private func detail(for advisory: InjuryLimitationAdvisory) -> String {
        switch advisory.decision {
        case .clear:
            return ""
        case .modify(_, let cue):
            return cue
        case .avoid(_, let cue, _):
            if let swap = advisory.substitutionName {
                return "\(cue) Safer swap: \(swap)."
            }
            return cue
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Avoid with swap") {
    InjuryLimitationAdvisoryNoticeView(
        advisories: [
            InjuryLimitationAdvisory(
                exerciseName: "Overhead Barbell Press",
                decision: .avoid(
                    regions: [.shoulder],
                    cue: InjuryLimitationCopy.avoidCue,
                    substitution: nil
                ),
                substitutionName: "Landmine Press",
                isBlocking: false
            )
        ],
        onSwap: { _ in },
        onManage: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("Modify dark") {
    InjuryLimitationAdvisoryNoticeView(
        advisories: [
            InjuryLimitationAdvisory(
                exerciseName: "Back Squat (High Bar)",
                decision: .modify(regions: [.knee], cue: InjuryLimitationCopy.modifyCue),
                substitutionName: nil,
                isBlocking: false
            )
        ]
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}
#endif
