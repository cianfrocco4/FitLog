//
//  ExerciseEquipmentFilterChips.swift
//  FitLog
//
//  Horizontal equipment chips for exercise picker and library search sheets.
//

import SwiftUI

struct ExerciseEquipmentFilterChips: View {
    @Binding var selection: ExerciseEquipmentChip

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ExerciseEquipmentChip.allCases) { chip in
                    chipButton(chip)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Equipment filter")
    }

    private func chipButton(_ chip: ExerciseEquipmentChip) -> some View {
        let isOn = selection == chip
        return Button {
            selection = chip
        } label: {
            Text(chip.rawValue)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(isOn ? FitlogPalette.obsidian : FitlogPalette.primaryText)
                .background(
                    Capsule().fill(isOn ? FitlogPalette.ice : FitlogPalette.card)
                )
                .overlay(
                    Capsule().strokeBorder(isOn ? Color.clear : FitlogPalette.cardBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(chip.accessibilityIdentifier)
        .accessibilityLabel(chip.rawValue)
        .accessibilityHint(isOn ? "Selected" : "Filters exercises by \(chip.rawValue.lowercased())")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Pins equipment chips above a searchable list without covering the search field.
struct ExerciseEquipmentFilterInset: ViewModifier {
    @Binding var selection: ExerciseEquipmentChip

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            ExerciseEquipmentFilterChips(selection: $selection)
                .background(.bar)
        }
    }
}

extension View {
    func exerciseEquipmentFilterInset(selection: Binding<ExerciseEquipmentChip>) -> some View {
        modifier(ExerciseEquipmentFilterInset(selection: selection))
    }
}

#Preview("Equipment chips") {
    struct Host: View {
        @State private var chip = ExerciseEquipmentChip.all
        var body: some View {
            ExerciseEquipmentFilterChips(selection: $chip)
        }
    }
    return Host()
}
