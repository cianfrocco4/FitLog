//
//  HomeHairlineRow.swift
//  FitLog
//
//  Single-line Home row with a trailing chevron and a bottom hairline.
//

import SwiftUI

struct HomeHairlineRow: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var accessibilityHintText: String
    var accessibilityIdentifier: String? = nil
    var action: () -> Void
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: CarbideSpacing.sm) {
                if HomeUtilityRowLayout.showsLeadingIcon(systemImage: systemImage), let systemImage {
                    Image(systemName: systemImage)
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .frame(width: HomeUtilityRowLayout.leadingIconWidth)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.primaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: CarbideSpacing.xs)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, CarbideSpacing.rowVerticalPadding)
            .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(.isButton)
        .modifier(HomeOptionalAccessibilityIdentifier(identifier: accessibilityIdentifier))
    }

    private var accessibilityLabel: String {
        if let subtitle, !subtitle.isEmpty {
            return "\(title). \(subtitle)"
        }
        return title
    }
}

private struct HomeOptionalAccessibilityIdentifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

#if DEBUG
#Preview("Hairline row") {
    HomeHairlineRow(
        title: "Readiness 85 · Ready to push",
        accessibilityHintText: "Opens readiness details",
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}
#endif
