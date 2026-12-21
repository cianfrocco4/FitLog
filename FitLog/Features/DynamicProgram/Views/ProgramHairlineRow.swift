//
//  ProgramHairlineRow.swift
//  FitLog
//
//  Compact Robinhood-style row: label left, value + chevron right.
//

import SwiftUI

struct ProgramHairlineRow: View {
    let title: String
    var value: String? = nil
    var subtitle: String? = nil
    var showsChevron: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

struct ProgramHairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Summary row") {
    VStack(spacing: 0) {
        ProgramHairlineRow(title: "Split style", value: "Upper / Lower")
        ProgramHairlineDivider()
        ProgramHairlineRow(title: "Push", value: "6 slots", subtitle: "Chest, shoulders, triceps")
    }
    .padding(.horizontal, 20)
    .carbideScreen()
}

#Preview("Dark XXL") {
    ProgramHairlineRow(title: "Program length", value: "8 weeks")
        .padding(.horizontal, 20)
        .environment(\.sizeCategory, .accessibilityExtraExtraExtraLarge)
        .carbideScreen()
        .preferredColorScheme(.dark)
}
