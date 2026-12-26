//
//  TrialRecapSheetView.swift
//  FitLog
//
//  Robinhood-style Day-12 trial recap. Charge copy is omitted unless the
//  presentation model allows it.
//

import SwiftUI

struct TrialRecapSheetView: View {
    let model: TrialRecapSheetModel
    var onPrimary: () -> Void
    var onManageSubscription: () -> Void
    var onDismiss: () -> Void
    var onAppear: () -> Void = {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .accessibilityAddTraits(.isHeader)

                    Text(model.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .padding(.top, 8)

                    Text(model.body)
                        .font(.body)
                        .foregroundStyle(FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                        .padding(.bottom, 20)

                    if let emptyProgress = model.emptyProgress {
                        Text(emptyProgress)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .padding(.bottom, 8)
                    }

                    ForEach(Array(model.stats.enumerated()), id: \.element.id) { index, row in
                        statRow(title: row.title, value: row.value)
                        if index < model.stats.count - 1 || !model.topLifts.isEmpty {
                            hairline
                        }
                    }

                    if !model.topLifts.isEmpty {
                        Text(TrialRecapSheetPresentation.topLiftsTitle)
                            .font(.headline)
                            .foregroundStyle(FitlogPalette.primaryText)
                            .padding(.top, 20)
                            .padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)

                        ForEach(Array(model.topLifts.enumerated()), id: \.element.id) { index, lift in
                            statRow(
                                title: lift.exerciseName,
                                value: TrialRecapSheetPresentation.liftValue(lift, unit: model.weightUnit)
                            )
                            if index < model.topLifts.count - 1 {
                                hairline
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actionBar
            }
            .carbideScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.dismissTitle, action: onDismiss)
                        .accessibilityLabel(model.dismissTitle)
                        .accessibilityHint("Closes the trial recap")
                        .carbideToolbarTextButton()
                }
            }
        }
        .tint(FitlogPalette.accent)
        .accessibilityIdentifier("trialRecap.sheet")
        .onAppear(perform: onAppear)
    }

    private var actionBar: some View {
        VStack(spacing: 10) {
            Button(action: onPrimary) {
                Text(model.primaryTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.carbideProminent)
            .accessibilityLabel(model.primaryTitle)
            .accessibilityHint(primaryHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("trialRecap.primary")

            if model.showsManageSubscription {
                Button(model.manageTitle, action: onManageSubscription)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .accessibilityLabel(model.manageTitle)
                    .accessibilityHint("Opens App Store subscription management")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("trialRecap.manage")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(FitlogPalette.canvas)
    }

    private var primaryHint: String {
        model.mayMentionUpcomingCharge
            ? "Keeps Premium and closes this recap"
            : "Opens Premium plans"
    }

    private func statRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.body)
                .foregroundStyle(FitlogPalette.primaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Renewing recap") {
    TrialRecapSheetView(
        model: TrialRecapSheetPresentation.model(
            recap: TrialRecapPresentation(
                hoursRemaining: 36,
                willRenew: true,
                copyKind: .renewingWillCharge,
                expirationDate: Date().addingTimeInterval(36 * 3_600),
                dedupeKey: "preview-renewing"
            ),
            summary: TrialRecapSummary(
                workoutsLogged: 4,
                setsLogged: 62,
                totalVolumeLbRep: 18420,
                personalRecordCount: 3,
                topLifts: [
                    TrialRecapTopLift(exerciseName: "Bench Press", weightLb: 185, reps: 5)
                ],
                trialStartedAt: Date().addingTimeInterval(-12 * 24 * 3_600),
                trialExpiresAt: Date().addingTimeInterval(36 * 3_600)
            )
        ),
        onPrimary: {},
        onManageSubscription: {},
        onDismiss: {}
    )
}

#Preview("Cancelled recap") {
    TrialRecapSheetView(
        model: TrialRecapSheetPresentation.model(
            recap: TrialRecapPresentation(
                hoursRemaining: 20,
                willRenew: false,
                copyKind: .cancelledAccessEnds,
                expirationDate: Date().addingTimeInterval(20 * 3_600),
                dedupeKey: "preview-cancelled"
            ),
            summary: .empty
        ),
        onPrimary: {},
        onManageSubscription: {},
        onDismiss: {}
    )
    .preferredColorScheme(.dark)
}
