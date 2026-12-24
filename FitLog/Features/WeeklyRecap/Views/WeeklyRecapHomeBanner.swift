//
//  WeeklyRecapHomeBanner.swift
//  FitLog
//
//  Dismissible Home row for a newly available Sunday recap.
//

import SwiftUI

struct WeeklyRecapHomeBanner: View {
    let recap: WeeklyRecap
    var onOpen: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onOpen) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly recap available")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                            .multilineTextAlignment(.leading)
                        Text(recap.sessionsLine)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Weekly recap available. \(recap.sessionsLine)")
            .accessibilityHint("Opens this week's recap")
            .accessibilityAddTraits(.isButton)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss weekly recap")
            .accessibilityHint("Hides this week's recap banner")
            .accessibilityIdentifier(FitLogA11yID.weeklyRecapBannerDismiss)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: 1)
        }
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapBanner)
    }
}
