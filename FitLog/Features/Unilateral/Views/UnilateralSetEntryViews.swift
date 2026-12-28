//
//  UnilateralSetEntryViews.swift
//  FitLog
//
//  Left / right weight and reps entry for unilateral exercises. Bilateral
//  logger rows stay on the existing single-load layout.
//

import SwiftUI

enum UnilateralSetEntryField: Hashable {
    case leftWeight
    case leftReps
    case rightWeight
    case rightReps

    var side: ExerciseSide {
        switch self {
        case .leftWeight, .leftReps: return .left
        case .rightWeight, .rightReps: return .right
        }
    }

    var isWeight: Bool {
        switch self {
        case .leftWeight, .rightWeight: return true
        case .leftReps, .rightReps: return false
        }
    }
}

struct UnilateralSetEntryFields: View {
    let unitLabel: String
    @Binding var leftWeightText: String
    @Binding var leftRepsText: String
    @Binding var rightWeightText: String
    @Binding var rightRepsText: String
    var onLeftWeightChange: (String) -> Void
    var onLeftRepsChange: (String) -> Void
    var onRightWeightChange: (String) -> Void
    var onRightRepsChange: (String) -> Void
    var leftWarning: String? = nil
    var rightWarning: String? = nil
    var onFieldFocus: (() -> Void)? = nil
    var onFocusedFieldChange: ((UnilateralSetEntryField?) -> Void)? = nil
    var focusRequest: UnilateralSetEntryField? = nil

    @FocusState private var focusedField: UnilateralSetEntryField?

    init(
        unitLabel: String,
        leftWeightText: Binding<String>,
        leftRepsText: Binding<String>,
        rightWeightText: Binding<String>,
        rightRepsText: Binding<String>,
        onLeftWeightChange: @escaping (String) -> Void,
        onLeftRepsChange: @escaping (String) -> Void,
        onRightWeightChange: @escaping (String) -> Void,
        onRightRepsChange: @escaping (String) -> Void,
        leftWarning: String? = nil,
        rightWarning: String? = nil,
        onFieldFocus: (() -> Void)? = nil,
        onFocusedFieldChange: ((UnilateralSetEntryField?) -> Void)? = nil,
        focusRequest: UnilateralSetEntryField? = nil
    ) {
        self.unitLabel = unitLabel
        self._leftWeightText = leftWeightText
        self._leftRepsText = leftRepsText
        self._rightWeightText = rightWeightText
        self._rightRepsText = rightRepsText
        self.onLeftWeightChange = onLeftWeightChange
        self.onLeftRepsChange = onLeftRepsChange
        self.onRightWeightChange = onRightWeightChange
        self.onRightRepsChange = onRightRepsChange
        self.leftWarning = leftWarning
        self.rightWarning = rightWarning
        self.onFieldFocus = onFieldFocus
        self.onFocusedFieldChange = onFocusedFieldChange
        self.focusRequest = focusRequest
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sideRow(
                side: .left,
                weightText: $leftWeightText,
                repsText: $leftRepsText,
                onWeightChange: onLeftWeightChange,
                onRepsChange: onLeftRepsChange,
                warning: leftWarning
            )
            sideRow(
                side: .right,
                weightText: $rightWeightText,
                repsText: $rightRepsText,
                onWeightChange: onRightWeightChange,
                onRepsChange: onRightRepsChange,
                warning: rightWarning
            )
        }
        .onChange(of: focusedField) { _, newFocus in
            onFocusedFieldChange?(newFocus)
            if newFocus != nil {
                onFieldFocus?()
            }
        }
        .onChange(of: focusRequest) { _, requested in
            if focusedField != requested {
                focusedField = requested
            }
        }
        .onAppear {
            if let focusRequest, focusedField != focusRequest {
                focusedField = focusRequest
            }
        }
    }

    private func sideRow(
        side: ExerciseSide,
        weightText: Binding<String>,
        repsText: Binding<String>,
        onWeightChange: @escaping (String) -> Void,
        onRepsChange: @escaping (String) -> Void,
        warning: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Text(side.shortLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(warning == nil ? FitlogPalette.accent : FitlogPalette.coral)
                    .frame(width: 28, alignment: .leading)
                    .accessibilityHidden(true)
                TextField("Wt", text: weightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                    .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel(sideAccessibilityLabel("\(side.displayName) weight, \(unitLabel)", warning: warning))
                    .focused($focusedField, equals: side == .left ? .leftWeight : .rightWeight)
                    .inlineNumericPillHitTarget {
                        focusedField = side == .left ? .leftWeight : .rightWeight
                        onFieldFocus?()
                    }
                    .onChange(of: weightText.wrappedValue) { _, raw in
                        onWeightChange(raw)
                    }
                TextField("Reps", text: repsText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .carbideTabularNumericPill()
                    .frame(minWidth: CarbideHitTarget.minimum, minHeight: CarbideHitTarget.minimum)
                    .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                    .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                    .background(FitlogPalette.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                    .carbideTapTarget()
                    .accessibilityLabel(sideAccessibilityLabel("\(side.displayName) reps", warning: warning))
                    .focused($focusedField, equals: side == .left ? .leftReps : .rightReps)
                    .inlineNumericPillHitTarget {
                        focusedField = side == .left ? .leftReps : .rightReps
                        onFieldFocus?()
                    }
                    .onChange(of: repsText.wrappedValue) { _, raw in
                        onRepsChange(raw)
                    }
            }
            if let warning {
                Text(warning)
                    .font(.caption2)
                    .foregroundStyle(FitlogPalette.coral)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(warning)
            }
        }
    }

    private func sideAccessibilityLabel(_ base: String, warning: String?) -> String {
        guard let warning else { return base }
        return "\(base). \(warning)"
    }
}

struct UnilateralLoggedSetSummary: View {
    let entry: UnilateralSetEntry
    let unit: WeightDisplayUnit

    var body: some View {
        Text(UnilateralLogging.historySummary(for: entry, unit: unit))
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(FitlogPalette.primaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .accessibilityLabel(UnilateralLogging.historySummary(for: entry, unit: unit))
    }
}

struct UnilateralPRCaption: View {
    let caption: String

    var body: some View {
        Text(caption)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(FitlogPalette.highlight)
            .accessibilityLabel(caption)
    }
}

#Preview("Unilateral fields") {
    UnilateralSetEntryFields(
        unitLabel: "lb",
        leftWeightText: .constant("40"),
        leftRepsText: .constant("10"),
        rightWeightText: .constant("35"),
        rightRepsText: .constant("9"),
        onLeftWeightChange: { _ in },
        onLeftRepsChange: { _ in },
        onRightWeightChange: { _ in },
        onRightRepsChange: { _ in }
    )
    .padding()
}
