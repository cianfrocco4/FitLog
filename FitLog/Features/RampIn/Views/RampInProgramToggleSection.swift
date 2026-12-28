//
//  RampInProgramToggleSection.swift
//  FitLog
//
//  Optional Week-1 Ramp-in toggle for Build program flows.
//

import SwiftUI

struct RampInProgramToggleSection: View {
    @Environment(RampInModel.self) private var rampInModel

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Toggle(isOn: enabledBinding) {
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    Text(RampInCopy.builderToggleTitle)
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.primaryText)
                    Text(RampInCopy.subtitle)
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(FitlogPalette.accent)
            .carbideTapTarget()
            .accessibilityLabel(RampInCopy.builderToggleTitle)
            .accessibilityHint(RampInCopy.builderToggleHint)
            .accessibilityIdentifier(FitLogA11yID.rampInBuilderToggle)

            if rampInModel.isActive {
                HStack(spacing: CarbideSpacing.xs) {
                    ForEach(RampInSessionCount.allCases) { count in
                        sessionChip(count)
                    }
                }
                Text(rampInModel.progressLine)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                Text(RampInCopy.builderToggleHint)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(CarbideSpacing.sm)
        .background(
            FitlogPalette.card,
            in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
        )
        .accessibilityIdentifier(FitLogA11yID.rampInBuilderSection)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { rampInModel.isActive },
            set: { isOn in
                if isOn {
                    rampInModel.turnOn(sessionCount: rampInModel.sessionCount == .six ? .six : .default)
                } else {
                    rampInModel.turnOff()
                }
            }
        )
    }

    private func sessionChip(_ count: RampInSessionCount) -> some View {
        let selected = rampInModel.sessionCount == count
        return Button {
            rampInModel.setSessionCount(count)
        } label: {
            Text(count.displayTitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(.horizontal, CarbideSpacing.sm)
                .padding(.vertical, CarbideSpacing.xs)
                .background(
                    selected ? FitlogPalette.accent.opacity(0.16) : FitlogPalette.canvas,
                    in: Capsule()
                )
                .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count.displayTitle)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

#if DEBUG
#Preview("Ramp-in builder toggle") {
    RampInProgramToggleSection()
        .padding()
        .environment(RampInModel(store: InMemoryRampInStore()))
}
#endif
