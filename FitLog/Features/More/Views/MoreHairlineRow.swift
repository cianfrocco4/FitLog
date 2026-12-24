//
//  MoreHairlineRow.swift
//  FitLog
//
//  Robinhood-style More row: icon, title, optional trailing value, chevron.
//

import SwiftUI

struct MoreHairlineRow: View {
    let title: String
    let systemImage: String
    var value: String? = nil
    var showsChevron: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            Text(title)
                .font(.body)
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .lineLimit(1)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

#Preview("More row") {
    VStack(spacing: 0) {
        MoreHairlineRow(title: MoreTabPresentation.exerciseLibrary, systemImage: "books.vertical")
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
        MoreHairlineRow(title: MoreTabPresentation.subscription, systemImage: "sparkles", value: "Free")
    }
    .padding(.horizontal, 20)
    .carbideScreen()
}

#Preview("More row Dark") {
    MoreHairlineRow(title: MoreTabPresentation.account, systemImage: "person.crop.circle")
        .padding(.horizontal, 20)
        .carbideScreen()
        .preferredColorScheme(.dark)
}
