//
//  ConservativeTrainingPresetSettingsSection.swift
//  FitLog
//
//  Optional conservative preset picker with the required non-medical disclaimer.
//

import SwiftUI

struct ConservativeTrainingPresetSettingsSection: View {
    @Environment(ConservativeTrainingPresetModel.self) private var presetModel

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text(ConservativeTrainingPresetCopy.sectionTitle)
                .carbideSectionHeader()
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text(ConservativeTrainingPresetCopy.setupIntro)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: CarbideSpacing.xs) {
                ForEach(ConservativeTrainingPresetKind.allCases) { kind in
                    presetButton(kind)
                }
            }

            ConservativeTrainingPresetDisclaimerText()
        }
        .accessibilityIdentifier(FitLogA11yID.trainingPresetsSection)
    }

    private func presetButton(_ kind: ConservativeTrainingPresetKind) -> some View {
        let selected = presetModel.kind == kind
        return Button {
            presetModel.select(kind)
        } label: {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(kind.displayTitle)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(kind.helperText)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(CarbideSpacing.sm)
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
        .accessibilityLabel(kind.displayTitle)
        .accessibilityHint(kind.helperText)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(FitLogA11yID.trainingPresetOption(kind.rawValue))
    }
}

struct ConservativeTrainingPresetDisclaimerText: View {
    var body: some View {
        Text(ConservativeTrainingPresetCopy.disclaimer)
            .carbideCaption()
            .foregroundStyle(FitlogPalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(ConservativeTrainingPresetCopy.disclaimer)
            .accessibilityIdentifier(FitLogA11yID.trainingPresetsDisclaimer)
    }
}

struct ConservativeTrainingPresetSettingsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CarbideSpacing.sectionGap) {
                ConservativeTrainingPresetSettingsSection()
                RampInSettingsSection()
            }
            .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
            .padding(.vertical, CarbideSpacing.sm)
        }
        .background(FitlogPalette.canvas)
        .navigationTitle(ConservativeTrainingPresetCopy.featureTitle)
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier(FitLogA11yID.trainingPresetsView)
    }
}

struct ConservativeTrainingPresetNoticeView: View {
    let notice: ConservativeTrainingPresetNotice

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
            Text(notice.headline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.caution)
                .fixedSize(horizontal: false, vertical: true)
            if let name = notice.suggestedAlternativeName {
                Text("\(ConservativeTrainingPresetCopy.suggestedAlternative): \(name)")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(ConservativeTrainingPresetCopy.disclaimer)
                .font(.caption2)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice.accessibilityLabel)
        .accessibilityIdentifier(FitLogA11yID.trainingPresetGuardrailCue)
    }
}

struct ConservativeTrainingPresetBadge: View {
    var body: some View {
        Text(ConservativeTrainingPresetCopy.flaggedCue)
            .font(.caption.weight(.semibold))
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, CarbideSpacing.xs)
            .padding(.vertical, CarbideSpacing.xxs)
            .foregroundStyle(FitlogPalette.primaryText)
            .background(FitlogPalette.caution.opacity(0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(FitlogPalette.caution.opacity(0.28), lineWidth: 0.5))
            .accessibilityLabel(ConservativeTrainingPresetCopy.flaggedCue)
            .accessibilityAddTraits(.isStaticText)
    }
}

struct ConservativeTrainingPresetSwapBanner: View {
    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(ConservativeTrainingPresetCopy.swapBanner)
                .carbideBody()
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            ConservativeTrainingPresetDisclaimerText()
        }
        .padding(.vertical, CarbideSpacing.xxs)
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Preset settings") {
    NavigationStack {
        ConservativeTrainingPresetSettingsView()
            .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
            .environment(RampInModel(store: InMemoryRampInStore()))
    }
}

#Preview("Preset settings dark") {
    NavigationStack {
        ConservativeTrainingPresetSettingsView()
            .environment(
                ConservativeTrainingPresetModel(
                    store: InMemoryConservativeTrainingPresetStore(
                        envelope: ConservativeTrainingPresetEnvelopeV1(
                            kind: .pregnancyConservative,
                            activatedAt: Date()
                        )
                    )
                )
            )
            .environment(RampInModel(store: InMemoryRampInStore()))
    }
    .preferredColorScheme(.dark)
}

#Preview("Preset notice") {
    ConservativeTrainingPresetNoticeView(
        notice: ConservativeTrainingPresetNotice(
            headline: ConservativeTrainingPresetCopy.flaggedCue,
            detail: ConservativeTrainingPresetCopy.disclaimer,
            suggestedAlternativeName: "Incline Dumbbell Press",
            accessibilityLabel: ConservativeTrainingPresetCopy.disclaimer
        )
    )
    .padding()
}
#endif
