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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(presentation.summaryHeadline)
                            .font(.largeTitle.weight(.bold))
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
                    lockSection

                    Text(AthleteStatusPresentation.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(AthleteStatusPresentation.disclaimer)
                }
                .padding(20)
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
                    .padding(.vertical, 12)
                    .accessibilityLabel("No active limitations")
                hairline
            } else {
                ForEach(activeLimitations) { limitation in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LimitationCopy.displayTitle(region: limitation.region, side: limitation.side))
                            .font(.body)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(limitation.mode.displayTitle)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .padding(.vertical, 12)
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
            } label: {
                Text(LimitationCopy.manageLimitations)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .accessibilityLabel(LimitationCopy.manageLimitations)
            .accessibilityHint("Opens injuries and limitations")
            hairline
        }
    }

    private var lockSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Consistency Lock")
            if let activeLock {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ConsistencyLockCopy.homeHeadline(reason: activeLock.reason))
                        .font(.body)
                        .foregroundStyle(FitlogPalette.primaryText)
                    Text(ConsistencyLockCopy.homeDetail(plannedEndDate: activeLock.plannedEndDate))
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            } else {
                Text("Consistency Lock is off.")
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.vertical, 12)
                    .accessibilityLabel("Consistency Lock is off")
            }
            hairline

            NavigationLink {
                ConsistencyLockView()
                    .environment(consistencyLockModel)
            } label: {
                Text(activeLock == nil ? "Manage Consistency Lock" : "Review Consistency Lock")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .accessibilityHint("Opens Consistency Lock")
            hairline
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(FitlogPalette.secondaryText)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: 1)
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
    .preferredColorScheme(.dark)
}
#endif
