//
//  RampInSettingsSection.swift
//  FitLog
//
//  Toggleable Ramp-in preset for Training presets.
//

import SwiftUI

struct RampInSettingsSection: View {
    @Environment(RampInModel.self) private var rampInModel

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text(RampInCopy.featureTitle)
                .carbideSectionHeader()
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text(RampInCopy.subtitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(isOn: enabledBinding) {
                Text(RampInCopy.featureTitle)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
            }
            .tint(FitlogPalette.accent)
            .carbideTapTarget()
            .accessibilityLabel(RampInCopy.featureTitle)
            .accessibilityHint(RampInCopy.subtitle)
            .accessibilityIdentifier(FitLogA11yID.rampInToggle)

            if rampInModel.isEnabled {
                sessionCountPicker
                if rampInModel.isActive {
                    Text(rampInModel.progressLine)
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityIdentifier(FitLogA11yID.rampInProgress)
                }
                Button(RampInCopy.turnOff) {
                    rampInModel.turnOff()
                }
                .carbideTapTarget()
                .accessibilityLabel(RampInCopy.turnOff)
                .accessibilityHint("Turns Ramp-in off and restores usual targets")
                .accessibilityIdentifier(FitLogA11yID.rampInTurnOff)
            }

            Text(RampInCopy.recommendOnlyHint)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text(RampInCopy.disclaimer)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier(FitLogA11yID.rampInSection)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { rampInModel.isEnabled && rampInModel.isActive },
            set: { isOn in
                if isOn {
                    rampInModel.turnOn(sessionCount: rampInModel.sessionCount)
                } else {
                    rampInModel.turnOff()
                }
            }
        )
    }

    private var sessionCountPicker: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(RampInCopy.sessionCountTitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
            HStack(spacing: CarbideSpacing.xs) {
                ForEach(RampInSessionCount.allCases) { count in
                    sessionCountButton(count)
                }
            }
        }
    }

    private func sessionCountButton(_ count: RampInSessionCount) -> some View {
        let selected = rampInModel.sessionCount == count
        return Button {
            rampInModel.setSessionCount(count)
        } label: {
            Text(count.displayTitle)
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, CarbideSpacing.xs)
                .background(
                    selected ? FitlogPalette.accent.opacity(0.16) : FitlogPalette.card,
                    in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                        .strokeBorder(
                            selected ? FitlogPalette.accent : FitlogPalette.cardBorder,
                            lineWidth: selected ? 1.5 : CarbideSpacing.hairlineDividerHeight
                        )
                )
                .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count.displayTitle)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(FitLogA11yID.rampInSessionCount(count.rawValue))
    }
}

#if DEBUG
#Preview("Ramp-in settings") {
    RampInSettingsSection()
        .padding()
        .environment(RampInModel(store: InMemoryRampInStore()))
}

#Preview("Ramp-in settings dark") {
    RampInSettingsSection()
        .padding()
        .environment(
            RampInModel(
                store: InMemoryRampInStore(
                    envelope: RampInEnvelopeV1(
                        isEnabled: true,
                        sessionCount: .three,
                        completedSessions: 1,
                        countedSessionIDs: [],
                        startedAt: Date(),
                        completedAt: nil,
                        dismissedInactivityGapKey: nil
                    )
                )
            )
        )
        .preferredColorScheme(.dark)
}
#endif
