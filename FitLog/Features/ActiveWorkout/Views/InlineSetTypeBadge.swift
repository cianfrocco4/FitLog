//
//  InlineSetTypeBadge.swift
//  FitLog
//
//  Compact set-type badge: tap cycles, long-press / menu picks any type.
//

import SwiftUI

struct InlineSetTypeBadge: View {
    @Binding var selection: ExerciseSetType
    var dropSetEnabled: Bool = true
    var setNumber: Int = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cycleTick = 0

    var body: some View {
        Button {
            selection = WorkoutSetTypeCycle.next(after: selection, dropSetEnabled: dropSetEnabled)
            cycleTick += 1
        } label: {
            Text(WorkoutSetTypeCycle.rowBadge(for: selection))
                .font(.caption2.weight(.bold))
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44)
                .background(badgeColor.opacity(0.16), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .contextMenu {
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
        }
        .sensoryFeedback(.selection, trigger: cycleTick)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selection)
        .accessibilityLabel("Set \(setNumber) type \(selection.logPickerLabel)")
        .accessibilityHint("Cycles Working, Warm-up, Drop, Failure, AMRAP, and Timed. Long press for the full list.")
        .accessibilityIdentifier(FitLogA11yID.inlineSetTypeBadge(setNumber: setNumber))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Next set type") {
            selection = WorkoutSetTypeCycle.next(after: selection, dropSetEnabled: dropSetEnabled)
        }
    }

    private var badgeColor: Color {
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
