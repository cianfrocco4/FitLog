//
//  InlineSetTypeBadge.swift
//  FitLog
//
//  Compact set-type badge. Tap opens a menu so the lifter can pick the type
//  directly without a separate chip row.
//

import SwiftUI

struct InlineSetTypeBadge: View {
    @Binding var selection: ExerciseSetType
    var dropSetEnabled: Bool = true
    var setNumber: Int = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Menu {
            ForEach(WorkoutSetTypeCycle.cycleTypes(dropSetEnabled: dropSetEnabled), id: \.self) { type in
                Button {
                    selection = type
                } label: {
                    if selection == type {
                        Label(type.logPickerLabel, systemImage: "checkmark")
                    } else {
                        Text(type.logPickerLabel)
                    }
                }
            }
        } label: {
            Text(WorkoutSetTypeCycle.rowBadge(for: selection))
                .carbideCaption()
                .fontWeight(.bold)
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(.horizontal, CarbideSpacing.xs)
                .carbideTapTarget()
                .background(badgeTint.opacity(InlineSetTypeBadgeContrast.badgeTintOpacity), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selection)
        .accessibilityLabel("Set \(setNumber) type \(selection.logPickerLabel)")
        .accessibilityHint("Opens Working, Warm-up, Drop, Failure, AMRAP, and Timed.")
        .accessibilityIdentifier(FitLogA11yID.inlineSetTypeBadge(setNumber: setNumber))
        .accessibilityAddTraits(.isButton)
    }

    private var badgeTint: Color {
        switch selection {
        case .warmup: return FitlogPalette.caution
        case .dropSet: return FitlogPalette.accent
        case .failure: return FitlogPalette.destructive
        case .amrap, .timed: return FitlogPalette.secondaryText
        default: return FitlogPalette.secondaryText
        }
    }
}

#Preview("Working") {
    struct Host: View {
        @State private var type = ExerciseSetType.working
        var body: some View {
            InlineSetTypeBadge(selection: $type, setNumber: 1)
                .padding()
        }
    }
    return Host()
}

#Preview("Warm-up dark") {
    struct Host: View {
        @State private var type = ExerciseSetType.warmup
        var body: some View {
            InlineSetTypeBadge(selection: $type, setNumber: 2)
                .padding()
                .background(FitlogPalette.canvas)
        }
    }
    return Host()
        .preferredColorScheme(.dark)
}
