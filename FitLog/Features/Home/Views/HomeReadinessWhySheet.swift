//
//  HomeReadinessWhySheet.swift
//  FitLog
//
//  Native half-sheet for today's readiness adjustment. Home keeps the pill,
//  subtitle, and Start button in place while this is open.
//

import SwiftUI

struct HomeReadinessWhySheet: View {
    let presentation: HomeReadinessWhyPresentation
    let adjustment: ReadinessDailyPlanAdjustment
    var plannedExercises: [WorkoutExercise] = []
    var dayKey: String = TrainingProgramState.dayKey(for: Date())
    var showsConnectHealth: Bool = false
    var connectHealthTitle: String = "Connect Apple Health"
    var connectAppleHealth: () async -> HomeAppleHealthConnectOutcome = { .connected }
    @Binding var routedHealthGuidanceKind: HomeAppleHealthGuidanceKind?
    var onUseAdjustedTargets: () -> Void
    var onUsePlannedTargets: () -> Void
    var onDismiss: () -> Void

    @State private var healthGuidanceKind: HomeAppleHealthGuidanceKind?
    @State private var isConnectingHealth = false
    @State private var overlayStore = ReadinessDailyPlanOverlayStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                    Text(HomeReadinessWhyPresentation.sheetTitle)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .accessibilityAddTraits(.isHeader)

                    Text(presentation.summary)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(presentation.summary)

                    ReadinessDailyPlanSection(
                        adjustment: adjustment,
                        plannedExercises: plannedExercises,
                        overlayActive: overlayStore.isActive(dayKey: dayKey),
                        dayKey: dayKey,
                        showsHeadline: false,
                        showsWhyHeading: false,
                        showsConnectHealth: showsConnectHealth,
                        connectHealthTitle: connectHealthTitle,
                        onConnectHealth: connectHealthFromSheet,
                        onUseAdjustedTargets: onUseAdjustedTargets,
                        onUsePlannedTargets: onUsePlannedTargets
                    )
                }
                .padding(CarbideSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(HomeReadinessWhyPresentation.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(HomeReadinessWhyPresentation.doneTitle, action: onDismiss)
                        .accessibilityHint("Closes why today is adjusted")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.homeReadinessWhySheet)
        .sheet(item: presentedHealthGuidanceKind) { kind in
            HomeAppleHealthPermissionSheet(kind: kind) {
                healthGuidanceKind = nil
                routedHealthGuidanceKind = nil
            }
        }
    }

    private var presentedHealthGuidanceKind: Binding<HomeAppleHealthGuidanceKind?> {
        Binding(
            get: { healthGuidanceKind ?? routedHealthGuidanceKind },
            set: { newValue in
                healthGuidanceKind = newValue
                routedHealthGuidanceKind = newValue
            }
        )
    }

    private func connectHealthFromSheet() {
        guard !isConnectingHealth else { return }
        isConnectingHealth = true
        Task {
            let outcome = await connectAppleHealth()
            isConnectingHealth = false
            var handoff = HomeAppleHealthGuidanceHandoffState(isReadinessWhyPresented: true)
            if let kind = HomeAppleHealthGuidanceHandoff.guidanceKind(from: outcome) {
                handoff.requestGuidance(kind)
                healthGuidanceKind = handoff.readinessWhyGuidance
            }
        }
    }
}

struct HomeReadinessWhyUnavailableSheet: View {
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            Text("Today's readiness details are no longer available.")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(CarbideSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(FitlogPalette.canvas)
                .navigationTitle(HomeReadinessWhyPresentation.sheetTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(HomeReadinessWhyPresentation.doneTitle, action: onDismiss)
                            .carbideToolbarTextButton()
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.homeReadinessWhySheet)
    }
}

#if DEBUG
#Preview("Why today is adjusted") {
    HomeReadinessWhySheet(
        presentation: HomeReadinessWhyPresentation.make(
            adjustment: ReadinessDailyPlanAdjustment(
                mode: .moderateIntensity,
                setMultiplier: 0.75,
                targetRPEDelta: -1,
                headline: "Adjusted for moderate readiness.",
                reasons: [
                    AdjustmentReason(
                        component: .sleep,
                        signalText: "You slept 5h 30m — shorter than the 7–8h target for lifters.",
                        direction: .drag
                    )
                ],
                missingHealthSignals: [],
                dataBasis: .fullHealth,
                confidence: .high,
                notes: []
            ),
            summary: "Adjusted for moderate readiness · 9 sets"
        ),
        adjustment: ReadinessDailyPlanAdjustment(
            mode: .moderateIntensity,
            setMultiplier: 0.75,
            targetRPEDelta: -1,
            headline: "Adjusted for moderate readiness.",
            reasons: [
                AdjustmentReason(
                    component: .sleep,
                    signalText: "You slept 5h 30m — shorter than the 7–8h target for lifters.",
                    direction: .drag
                )
            ],
            missingHealthSignals: [],
            dataBasis: .fullHealth,
            confidence: .high,
            notes: []
        ),
        routedHealthGuidanceKind: .constant(nil),
        onUseAdjustedTargets: {},
        onUsePlannedTargets: {},
        onDismiss: {}
    )
    .preferredColorScheme(.dark)
}
#endif
