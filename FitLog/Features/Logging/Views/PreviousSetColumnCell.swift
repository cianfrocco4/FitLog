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
        .frame(
            minWidth: ActiveWorkoutSetTableColumns.previousMinWidth,
            maxWidth: previousSet?.unilateral == nil
                ? ActiveWorkoutSetTableColumns.previousMaxWidth
                : 120,
            alignment: .center
        )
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

struct ActiveWorkoutSetTableHeader: View {
    var showsComplete: Bool = true
    var includesSetTypeColumn: Bool = false
    var includesEffortColumn: Bool = false
    var timedReps: Bool = false
    var weightAlignment: Alignment = .center

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            headerRow(useCompactLabels: false)
            headerRow(useCompactLabels: true)
        }
        .activeWorkoutSetRowDynamicTypeLimit()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func headerRow(useCompactLabels: Bool) -> some View {
        HStack(spacing: ActiveWorkoutSetTableColumns.rowSpacing) {
            Text("Set")
                .activeWorkoutSetNumberColumn(alignment: .center)
            if includesSetTypeColumn {
                ActiveWorkoutSetTypeHeaderSpacer()
            }
            Text("Prev")
                .activeWorkoutPreviousColumn()
                .accessibilityLabel(PreviousSetColumnAccessibility.headerLabel)
                .accessibilityHint(PreviousSetColumnAccessibility.headerHint)
            Text(useCompactLabels ? "Wt" : "Weight")
                .activeWorkoutWeightColumn(contentAlignment: weightAlignment)
                .accessibilityLabel("Weight")
            Text("Reps")
                .activeWorkoutRepsColumn(timed: timedReps, contentAlignment: .center)
            if includesEffortColumn {
                if useCompactLabels {
                    Text("Eff")
                        .activeWorkoutEffortColumn()
                        .accessibilityLabel("Effort")
                } else {
                    Color.clear
                        .activeWorkoutEffortColumn()
                        .accessibilityHidden(true)
                }
            }
            if showsComplete {
                Text("✓")
                    .activeWorkoutCompleteColumn()
                    .accessibilityLabel("Complete")
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(FitlogPalette.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(useCompactLabels ? 0.55 : 0.85)
        .layoutPriority(dynamicTypeSize.isAccessibilitySize ? 1 : 0)
    }
}

/// Set-type badge column for compact logged rows (aligned with upcoming `InlineSetTypeBadge`).
struct LoggedSetTypeColumnBadge: View {
    let set: LoggedSet

    private func chipColor(for setType: ExerciseSetType) -> Color {
        switch setType {
        case .warmup: return FitlogPalette.caution
        case .dropSet: return FitlogPalette.accent
        case .failure: return FitlogPalette.destructive
        case .timed: return FitlogPalette.accent
        case .amrap: return FitlogPalette.highlight
        case .working: return .secondary
        case .intervalWork: return FitlogPalette.chartSecondary
        case .intervalRest: return FitlogPalette.caution
        case .steadyState: return FitlogPalette.success
        }
    }

    var body: some View {
        Group {
            if let badge = WorkoutSetTypeCycle.compactBadge(for: set.setType) ?? set.setTypeBadgeLabel {
                Text(badge)
                    .carbideCaption()
                    .fontWeight(.bold)
                    .padding(.horizontal, CarbideSpacing.xxs)
                    .padding(.vertical, 2)
                    .background(chipColor(for: set.setType).opacity(InlineSetTypeBadgeContrast.badgeTintOpacity), in: Capsule())
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel(set.setType.logPickerLabel)
            } else {
                Text(WorkoutSetTypeCycle.rowBadge(for: .working))
                    .carbideCaption()
                    .fontWeight(.bold)
                    .padding(.horizontal, CarbideSpacing.xs)
                    .hidden()
            }
        }
        .activeWorkoutSetTypeColumn()
    }
}

/// Hidden `Work` badge metrics so the header spacer tracks Dynamic Type with `InlineSetTypeBadge`.
private struct ActiveWorkoutSetTypeHeaderSpacer: View {
    var body: some View {
        Text(WorkoutSetTypeCycle.rowBadge(for: .working))
            .carbideCaption()
            .fontWeight(.bold)
            .padding(.horizontal, CarbideSpacing.xs)
            .frame(minWidth: CarbideHitTarget.minimum)
            .minimumScaleFactor(1)
            .hidden()
            .activeWorkoutSetTypeColumn()
            .accessibilityHidden(true)
    }
}

#Preview("Prev cell") {
    VStack(alignment: .leading, spacing: 8) {
        ActiveWorkoutSetTableHeader(includesSetTypeColumn: true, includesEffortColumn: true)
        HStack(spacing: ActiveWorkoutSetTableColumns.rowSpacing) {
            Text("1").activeWorkoutSetNumberColumn(alignment: .center)
            Text("Work").activeWorkoutSetTypeColumn()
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
            Text("135").activeWorkoutWeightColumn(contentAlignment: .trailing)
            Text("8").activeWorkoutRepsColumn()
            Text("RPE").activeWorkoutEffortColumn()
            Image(systemName: "checkmark.circle.fill")
                .activeWorkoutCompleteColumn()
        }
        .font(.caption.monospacedDigit())
        HStack(spacing: ActiveWorkoutSetTableColumns.rowSpacing) {
            Text("2").activeWorkoutSetNumberColumn(alignment: .center)
            Text("Work").activeWorkoutSetTypeColumn()
            PreviousSetColumnCell(
                setNumber: 2,
                previousSet: nil,
                unit: .pounds
            )
            Text("—").activeWorkoutWeightColumn(contentAlignment: .trailing)
            Text("—").activeWorkoutRepsColumn()
            Text("RPE").activeWorkoutEffortColumn()
            Image(systemName: "circle")
                .activeWorkoutCompleteColumn()
        }
        .font(.caption.monospacedDigit())
    }
    .padding()
}
