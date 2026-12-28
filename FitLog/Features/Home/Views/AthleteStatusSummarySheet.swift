//
//  AthleteStatusSummarySheet.swift
//  FitLog
//
//  Unified Athlete Status half-sheet for Home and More. Hero content stays put
//  while this summary is open.
//

import SwiftUI

struct AthleteStatusSummarySheet: View {
    let presentation: AthleteStatusPresentation
    let activeLimitations: [TrainingLimitation]
    let activeLock: ConsistencyLockWindow?
    let exerciseLibrary: [Exercise]
    var displayName: (Exercise) -> String = { $0.name }
    var onDismiss: () -> Void

    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(ConsistencyLockModel.self) private var consistencyLockModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(RampInModel.self) private var rampInModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.lg) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(presentation.summaryHeadline)
                            .carbideScreenTitle()
                            .foregroundStyle(FitlogPalette.primaryText)
                            .accessibilityAddTraits(.isHeader)
                        Text(presentation.summaryDetail)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(presentation.sheetAccessibilitySummary)

                    limitationsSection
                    presetSection
                    lockSection

                    Text(AthleteStatusPresentation.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(AthleteStatusPresentation.disclaimer)
                }
                .padding(CarbideSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(AthleteStatusPresentation.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                        .accessibilityHint("Closes Athlete Status")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.athleteStatusSheet)
    }

    private var limitationsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Training limitations")
            if activeLimitations.isEmpty {
                Text("No active limitations.")
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, CarbideSpacing.rowVerticalPadding)
                    .accessibilityLabel("No active limitations")
                hairline
            } else {
                ForEach(activeLimitations) { limitation in
                    VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                        Text(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side))
                            .carbideBody()
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(limitation.mode.displayTitle)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .padding(.vertical, CarbideSpacing.rowVerticalPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        "\(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side)), \(limitation.mode.displayTitle)"
                    )
                    hairline
                }
            }

            NavigationLink {
                TrainingLimitationsView(exerciseLibrary: exerciseLibrary, displayName: displayName)
                    .environment(trainingLimitationsModel)
                    .environment(easeBackInRampModel)
                    .environment(conservativeTrainingPresetModel)
            } label: {
                Text(LimitationCopy.manageLimitations)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .carbideTapTarget()
            }
            .accessibilityLabel(LimitationCopy.manageLimitations)
            .accessibilityHint("Opens injuries and limitations")
            hairline
        }
    }

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(ConservativeTrainingPresetCopy.sectionTitle)
            Text(
                conservativeTrainingPresetModel.isActive
                    ? ConservativeTrainingPresetCopy.athleteStatusActive(conservativeTrainingPresetModel.kind)
                    : ConservativeTrainingPresetCopy.athleteStatusOff
            )
            .carbideBody()
            .foregroundStyle(FitlogPalette.primaryText)
            .padding(.vertical, CarbideSpacing.rowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(
                conservativeTrainingPresetModel.isActive
                    ? ConservativeTrainingPresetCopy.athleteStatusActive(conservativeTrainingPresetModel.kind)
                    : ConservativeTrainingPresetCopy.athleteStatusOff
            )
            hairline

            NavigationLink {
                ConservativeTrainingPresetSettingsView()
                    .environment(conservativeTrainingPresetModel)
                    .environment(rampInModel)
            } label: {
                Text(ConservativeTrainingPresetCopy.managePresets)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .carbideTapTarget()
            }
            .accessibilityLabel(ConservativeTrainingPresetCopy.managePresets)
            .accessibilityHint(ConservativeTrainingPresetCopy.moreRowHint)
            ConservativeTrainingPresetDisclaimerText()
                .padding(.vertical, CarbideSpacing.xs)
            hairline

            Text(
                rampInModel.isActive
                    ? RampInCopy.athleteStatusActive(progressLine: rampInModel.progressLine)
                    : RampInCopy.athleteStatusOff
            )
            .carbideBody()
            .foregroundStyle(FitlogPalette.primaryText)
            .padding(.vertical, CarbideSpacing.rowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(RampInCopy.subtitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            hairline
        }
    }

    private var lockSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Consistency Lock")
            if let activeLock {
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    Text(ConsistencyLockCopy.homeHeadline(reason: activeLock.reason))
                        .carbideBody()
                        .foregroundStyle(FitlogPalette.primaryText)
                    Text(ConsistencyLockCopy.homeDetail(plannedEndDate: activeLock.plannedEndDate))
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .padding(.vertical, CarbideSpacing.rowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            } else {
                Text("Consistency Lock is off.")
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, CarbideSpacing.rowVerticalPadding)
                    .accessibilityLabel("Consistency Lock is off")
            }
            hairline

            NavigationLink {
                ConsistencyLockView()
                    .environment(consistencyLockModel)
            } label: {
                Text(activeLock == nil ? "Manage Consistency Lock" : "Review Consistency Lock")
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .carbideTapTarget()
            }
            .accessibilityHint("Opens Consistency Lock")
            hairline
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(FitlogPalette.secondaryText)
            .padding(.bottom, CarbideSpacing.xxs)
            .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: CarbideSpacing.hairlineDividerHeight)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Athlete Status clear") {
    AthleteStatusSummarySheet(
        presentation: AthleteStatusPresentation.make(activeLimitationCount: 0, lockReason: nil),
        activeLimitations: [],
        activeLock: nil,
        exerciseLibrary: [],
        onDismiss: {}
    )
    .environment(TrainingLimitationsModel(store: InMemoryLimitationStore()))
    .environment(ConsistencyLockModel(store: InMemoryConsistencyLockStore()))
    .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
    .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
    .environment(RampInModel(store: InMemoryRampInStore()))
}

#Preview("Athlete Status combined dark") {
    AthleteStatusSummarySheet(
        presentation: AthleteStatusPresentation.make(activeLimitationCount: 2, lockReason: .travel),
        activeLimitations: [
            TrainingLimitation(region: .shoulder, side: .left, mode: .avoid),
            TrainingLimitation(region: .knee, mode: .modifyCapLoad)
        ],
        activeLock: ConsistencyLockWindow(startDate: Date(), reason: .travel),
        exerciseLibrary: StrengthExerciseSeed.allExercises(),
        onDismiss: {}
    )
    .environment(TrainingLimitationsModel(store: InMemoryLimitationStore()))
    .environment(ConsistencyLockModel(store: InMemoryConsistencyLockStore()))
    .environment(EaseBackInRampModel(store: InMemoryEaseBackInRampStore()))
    .environment(ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore()))
    .environment(RampInModel(store: InMemoryRampInStore()))
    .preferredColorScheme(.dark)
}
#endif
