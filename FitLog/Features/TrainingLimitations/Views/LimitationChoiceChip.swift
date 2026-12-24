//
//  LimitationChoiceChip.swift
//  FitLog
//
//  Plain-text region, side, and preference chips for limitation preview and editing.
//

import SwiftUI

struct LimitationChoiceChip: View {
    let title: String
    let isSelected: Bool
    var accessibilityHintText: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(isSelected ? FitlogPalette.primaryText : FitlogPalette.secondaryText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 6)
                .background(
                    isSelected ? FitlogPalette.accent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isSelected ? FitlogPalette.accent : FitlogPalette.hairline,
                            lineWidth: isSelected ? 1.5 : 1
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct LimitationChipGrid<Item: Identifiable>: View {
    let items: [Item]
    let title: (Item) -> String
    let isSelected: (Item) -> Bool
    var accessibilityHintText: String
    var onSelect: (Item) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(items) { item in
                LimitationChoiceChip(
                    title: title(item),
                    isSelected: isSelected(item),
                    accessibilityHintText: accessibilityHintText,
                    action: { onSelect(item) }
                )
            }
        }
    }
}
