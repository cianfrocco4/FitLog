//
//  PreviousSetColumnCell.swift
//  FitLog
//
//  Compact Prev column cell: muted dash, or 1-tap fill of previous weight × reps.
//

import SwiftUI

struct PreviousSetColumnCell: View {
    let setNumber: Int
    let previousSet: LoggedSet?
    let unit: WeightDisplayUnit
    var onFill: ((LoggedSet) -> Void)? = nil

    @State private var fillHapticTick = 0

    private var compactValue: String {
        PreviousSetColumnLookup.compactLabel(for: previousSet, unit: unit)
    }

    private var isFillable: Bool {
        PreviousSetColumnLookup.isFillable(previousSet) && onFill != nil
    }

    var body: some View {
        Group {
            if isFillable, let previousSet, let onFill {
                Button {
                    onFill(previousSet)
                    fillHapticTick += 1
                } label: {
                    labelText
                }
                .buttonStyle(.plain)
            } else {
                labelText
            }
        }
        .frame(minWidth: 52, maxWidth: previousSet?.unilateral == nil ? 68 : 120, alignment: .center)
        .sensoryFeedback(.selection, trigger: fillHapticTick)
        .accessibilityIdentifier(PreviousSetColumnAccessibility.identifier(setNumber: setNumber))
        .accessibilityLabel(
            PreviousSetColumnAccessibility.label(
                setNumber: setNumber,
                compactValue: compactValue,
                unitLabel: unit.shortLabel,
                isFillable: isFillable
            )
        )
        .accessibilityHint(PreviousSetColumnAccessibility.hint(isFillable: isFillable))
        .accessibilityAddTraits(isFillable ? .isButton : [])
    }

    private var labelText: some View {
        Text(compactValue)
            .font(.caption.weight(isFillable ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(isFillable ? FitlogPalette.primaryText : FitlogPalette.secondaryText.opacity(0.7))
            .lineLimit(previousSet?.unilateral == nil ? 1 : 2)
            .minimumScaleFactor(0.65)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 32)
            .contentShape(Rectangle())
    }
}

enum ActiveWorkoutSetTableTrailingColumn: Equatable, Sendable {
    case complete
    case rest
}

struct ActiveWorkoutSetTableHeader: View {
    var trailing: ActiveWorkoutSetTableTrailingColumn = .complete

    var body: some View {
        HStack(spacing: 6) {
            Text("Set")
                .frame(width: 28, alignment: .leading)
            Text("Prev")
                .frame(minWidth: 52, maxWidth: 68, alignment: .center)
                .accessibilityLabel(PreviousSetColumnAccessibility.headerLabel)
                .accessibilityHint(PreviousSetColumnAccessibility.headerHint)
            Text("Weight")
                .frame(minWidth: 44, maxWidth: .infinity, alignment: .trailing)
            Text("Reps")
                .frame(width: 36, alignment: .center)
            switch trailing {
            case .complete:
                Text("✓")
                    .frame(width: 36, alignment: .center)
                    .accessibilityLabel("Complete")
            case .rest:
                Text("Rest")
                    .frame(width: 36, alignment: .trailing)
                    .accessibilityLabel("Rest")
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(FitlogPalette.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Prev cell") {
    VStack(alignment: .leading, spacing: 8) {
        ActiveWorkoutSetTableHeader(trailing: .rest)
        HStack(spacing: 6) {
            Text("1").frame(width: 28, alignment: .leading)
            PreviousSetColumnCell(
                setNumber: 1,
                previousSet: LoggedSet(
                    id: UUID(),
                    weight: 135,
                    reps: 8,
                    restTime: 90,
                    timestamp: Date(),
                    setType: .working
                ),
                unit: .pounds,
                onFill: { _ in }
            )
            Text("135").frame(minWidth: 44, maxWidth: .infinity, alignment: .trailing)
            Text("8").frame(width: 36)
            Text("1:30")
                .frame(width: 36, alignment: .trailing)
        }
        .font(.caption.monospacedDigit())
        HStack(spacing: 6) {
            Text("2").frame(width: 28, alignment: .leading)
            PreviousSetColumnCell(
                setNumber: 2,
                previousSet: nil,
                unit: .pounds
            )
            Text("—").frame(minWidth: 44, maxWidth: .infinity, alignment: .trailing)
            Text("—").frame(width: 36)
            Text("—")
                .frame(width: 36, alignment: .trailing)
        }
        .font(.caption.monospacedDigit())
    }
    .padding()
}
