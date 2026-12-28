//
//  DailyAdjustSheet.swift
//  FitLog
//

import SwiftUI

struct DailyAdjustSheet: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var aiService: AIService
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet

    let readinessScore: ReadinessScore?
    var readinessInputs: ReadinessInputs = .empty
    var completedSessionCount: Int = 0
    let plannedWorkout: Workout?
    var healthConnectState: ReadinessHealthConnectState = .connect
    var connectAppleHealth: () async -> HomeAppleHealthConnectOutcome = { .connected }
    @Binding var routedHealthGuidanceKind: HomeAppleHealthGuidanceKind?
    var onRequestSwap: ((FlaggedPlannedExercise) -> Void)? = nil

    @State private var viewModel = DailyAdjustViewModel()
    @State private var overlayStore = ReadinessDailyPlanOverlayStore.shared
    @State private var showFreeWhyPaywall = false
    @State private var showTrainingLimitations = false
    @State private var healthGuidanceKind: HomeAppleHealthGuidanceKind?
    @State private var isConnectingHealth = false

    private var dayKey: String {
        TrainingProgramState.dayKey(for: Date())
    }

    private var adjustment: ReadinessDailyPlanAdjustment {
        ReadinessDailyPlanAdjuster.adjust(
            score: readinessScore,
            inputs: readinessInputs,
            completedSessionCount: completedSessionCount,
            plannedWorkout: plannedWorkout,
            hasDynamicProgram: dataVM.dynamicProgramState != nil
        )
    }

    private var plannedExercises: [WorkoutExercise] {
        plannedWorkout?.exercises ?? []
    }

    private var plannedPlanRef: WorkoutPlanRef? {
        plannedWorkout.map { .workout($0.id) }
    }

    private var showsConnectHealth: Bool {
        (healthConnectState == .connect || healthConnectState == .noData)
            && (adjustment.dataBasis == .trainingLoadOnly || adjustment.dataBasis == .none)
    }

    private var connectHealthTitle: String {
        healthConnectState == .noData ? "Check Apple Health access" : "Connect Apple Health"
    }

    var body: some View {
        NavigationStack {
            Form {
                if !trainingLimitationsModel.active.isEmpty {
                    Section {
                        LimitationsSummaryPill(
                            text: LimitationSummaryFormatter.pillText(trainingLimitationsModel.active)
                        ) {
                            showTrainingLimitations = true
                        }
                    }
                }

                Section {
                    ReadinessDailyPlanSection(
                        adjustment: adjustment,
                        plannedExercises: plannedExercises,
                        overlayActive: overlayStore.isActive(dayKey: dayKey),
                        dayKey: dayKey,
                        showsConnectHealth: showsConnectHealth,
                        connectHealthTitle: connectHealthTitle,
                        onConnectHealth: connectHealthFromAdjustSheet,
                        onUseAdjustedTargets: {
                            overlayStore.accept(adjustment, dayKey: dayKey)
                        },
                        onUsePlannedTargets: {
                            overlayStore.revert(dayKey: dayKey)
                        },
                        flaggedPlannedExercises: flaggedToday,
                        onSwapFlaggedExercise: { item in
                            openSwap(for: item)
                        },
                        canSwapFlaggedExercise: { item in
                            LimitationSwapHandoff.canOpenSwap(
                                for: item,
                                currentVM: currentVM,
                                displayName: { dataVM.displayName(for: $0) },
                                plannedWorkout: plannedWorkout,
                                planRef: plannedPlanRef
                            )
                        },
                        unavailableSwapMessage: { item in
                            LimitationSwapHandoff.unavailableSwapMessage(
                                for: item,
                                currentVM: currentVM,
                                displayName: { dataVM.displayName(for: $0) },
                                plannedWorkout: plannedWorkout,
                                planRef: plannedPlanRef
                            )
                        },
                        onManageLimitations: { showTrainingLimitations = true }
                    )
                } header: {
                    Text("Today's adjustment")
                }

                if !entitlementStore.isPremium {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Want AI to rebuild today's session or your week around how you feel? Unlock AI adjustments with Premium.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("See Premium") {
                                showFreeWhyPaywall = true
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityHint("Shows Premium subscription options for AI plan adjustments")
                        }
                        .padding(.vertical, 4)
                    }
                } else {
                    aiAdjustmentSections
                }

                if let message = viewModel.applyResultMessage {
                    Section {
                        Text(message)
                            .font(.subheadline)
                        Button("Done") { dismiss() }
                            .buttonStyle(.borderedProminent)
                    }
                }

                if let error = viewModel.errorMessage {
                    Section {
                        Text(error)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Adjust today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
            .sheet(isPresented: $showFreeWhyPaywall) {
                PaywallView(triggerFeature: .aiCoach, analyticsSource: PaywallSource.dailyAdjustFreeWhy.rawValue)
                    .environment(entitlementStore)
            }
            .sheet(isPresented: $viewModel.showPaywall) {
                PaywallView(triggerFeature: .aiCoach, analyticsSource: PaywallSource.dailyAdjust.rawValue)
                    .environment(entitlementStore)
            }
            .sheet(isPresented: $showTrainingLimitations) {
                NavigationStack {
                    TrainingLimitationsView(
                        exerciseLibrary: dataVM.globalExercises,
                        displayName: { dataVM.resolvedDisplayName(for: $0) }
                    )
                }
                .environment(trainingLimitationsModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .environment(dataVM)
            }
            .sheet(item: presentedHealthGuidanceKind) { kind in
                HomeAppleHealthPermissionSheet(kind: kind) {
                    healthGuidanceKind = nil
                    routedHealthGuidanceKind = nil
                }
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

    private func connectHealthFromAdjustSheet() {
        guard !isConnectingHealth else { return }
        isConnectingHealth = true
        Task {
            let outcome = await connectAppleHealth()
            isConnectingHealth = false
            var handoff = HomeAppleHealthGuidanceHandoffState(isDailyAdjustPresented: true)
            if let kind = HomeAppleHealthGuidanceHandoff.guidanceKind(from: outcome) {
                handoff.requestGuidance(kind)
                healthGuidanceKind = handoff.dailyAdjustGuidance
            }
        }
    }

    private var flaggedToday: [FlaggedPlannedExercise] {
        viewModel.buildContext(
            dataVM: dataVM,
            readinessScore: readinessScore,
            plannedWorkout: plannedWorkout,
            activeLimitations: trainingLimitationsModel.active
        ).flaggedPlannedExercises
    }

    private func openSwap(for item: FlaggedPlannedExercise) {
        guard LimitationSwapHandoff.canOpenSwap(
            for: item,
            currentVM: currentVM,
            displayName: { dataVM.displayName(for: $0) },
            plannedWorkout: plannedWorkout,
            planRef: plannedPlanRef
        ) else { return }
        if let onRequestSwap {
            onRequestSwap(item)
            return
        }
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            _ = LimitationSwapHandoff.requestSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: plannedWorkout,
                planRef: plannedPlanRef,
                openWorkoutSheet: openCurrentWorkoutSheet
            )
        }
    }

    @ViewBuilder
    private var aiAdjustmentSections: some View {
        if let note = viewModel.availabilityNote {
            Section {
                Label(note, systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(note)
            }
        }

        Section("How are you feeling?") {
            TextField("Optional note (e.g. shoulders sore, slept poorly)", text: $viewModel.userNote, axis: .vertical)
                .lineLimit(3...6)
                .accessibilityLabel("How you feel today")
                .accessibilityHint("Optional note used to adjust today's plan")
        }

        Section {
            Button {
                Task {
                    await viewModel.generate(
                        dataVM: dataVM,
                        aiService: aiService,
                        entitlementStore: entitlementStore,
                        readinessScore: readinessScore,
                        plannedWorkout: plannedWorkout,
                        activeLimitations: trainingLimitationsModel.active
                    )
                }
            } label: {
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    Label("Suggest adjustment", systemImage: "sparkles")
                }
            }
            .disabled(viewModel.isLoading)
            .accessibilityHint("Generates a readiness-aware plan adjustment")
        }

        if let proposal = viewModel.proposal {
            Section("Recommendation") {
                Text(proposal.summary)
                    .font(.headline)
                Text(proposal.rationale)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(proposal.changes) { change in
                    Label(change.detail, systemImage: "arrow.triangle.branch")
                        .font(.subheadline)
                }
                Text("Route: \(proposal.routeUsed.rawValue) · Not medical advice")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Section {
                Button("Accept changes") {
                    viewModel.accept(dataVM: dataVM)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Applies the suggested changes to today's plan")

                Button("Dismiss") { dismiss() }
            }
        }
    }
}
