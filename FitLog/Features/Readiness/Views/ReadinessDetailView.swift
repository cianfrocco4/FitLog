//
//  ReadinessDetailView.swift
//  FitLog
//

import SwiftUI

private enum ReadinessHealthAppLink {
    static let healthApp = URL(string: "x-apple-health://")!
}

struct ReadinessDetailView: View {
    @Environment(DataManager.self) private var dataVM
    @Environment(EntitlementStore.self) private var entitlementStore
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @Environment(\.openCurrentWorkoutSheet) private var openCurrentWorkoutSheet
    @State private var showTrainingLimitations = false
    @Bindable var viewModel: ReadinessViewModel
    let dayKey: String

    @State private var showPaywall = false
    @State private var trendDays = 30
    @State private var healthGuidanceKind: HomeAppleHealthGuidanceKind?

    var body: some View {
        List {
            switch viewModel.connectState {
            case .hidden:
                EmptyView()
            case .connect:
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Connect Apple Health", systemImage: "heart.text.square.fill")
                            .font(.headline)
                        Text("Allow read access to sleep, resting heart rate, and HRV for a fuller readiness score. Training load is always included.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            Task {
                                let outcome = await viewModel.connectAppleHealth(
                                    dataVM: dataVM,
                                    dayKey: dayKey,
                                    userPreferences: userPreferences
                                )
                                switch outcome {
                                case .connected:
                                    break
                                case .presentPermissionGuidance:
                                    healthGuidanceKind = .permissions
                                case .presentUnavailableGuidance:
                                    healthGuidanceKind = .unavailable
                                }
                            }
                        } label: {
                            Label("Connect Apple Health", systemImage: "heart.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.isLoading || viewModel.isConnectingAppleHealth)
                        .accessibilityHint("Opens the Apple Health permission sheet")
                    }
                    .padding(.vertical, 4)
                }
            case .noData:
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("No recovery data yet", systemImage: "heart.slash")
                            .font(.headline)
                        Text("Apple Health is connected, but no recent sleep, HRV, or resting heart rate samples were found. Data from Apple Watch or other sources will appear here when available.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Link(destination: ReadinessHealthAppLink.healthApp) {
                            Label("Open Health app", systemImage: "arrow.up.forward.app")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Opens the Apple Health app")
                        Button {
                            Task {
                                let outcome = await viewModel.connectAppleHealth(
                                    dataVM: dataVM,
                                    dayKey: dayKey,
                                    userPreferences: userPreferences
                                )
                                switch outcome {
                                case .connected:
                                    break
                                case .presentPermissionGuidance:
                                    healthGuidanceKind = .permissions
                                case .presentUnavailableGuidance:
                                    healthGuidanceKind = .unavailable
                                }
                            }
                        } label: {
                            Label("Check Apple Health access", systemImage: "heart.text.square.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.isLoading || viewModel.isConnectingAppleHealth)
                        .accessibilityHint("Checks Apple Health samples and explains how to turn on Carbide sharing")
                    }
                    .padding(.vertical, 4)
                }
            }

            if let score = viewModel.todayScore {
                Section {
                    if score.isMeasured {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(score.score)")
                                .font(.system(size: 56, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(FitlogPalette.success)
                                .accessibilityLabel("Readiness score \(score.score) out of 100")
                            Text(score.band.displayTitle)
                                .font(.title3.weight(.semibold))
                            Text(score.summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)

                        ReadinessMetricTilesView(score: score)
                            .padding(.bottom, 4)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Readiness unavailable")
                                .font(.title3.weight(.semibold))
                            Text(score.summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Readiness score unavailable. \(score.summary)")
                    }
                }

                if score.isMeasured {
                    Section("How it's calculated") {
                        ForEach(score.components) { component in
                            ReadinessComponentRow(component: component)
                        }
                        Text("Readiness combines HRV vs your baseline, resting heart rate, sleep duration, and recent training load. It is not medical advice.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Today's plan") {
                    ReadinessDailyPlanSection(
                        adjustment: todayPlanAdjustment,
                        plannedExercises: plannedExercises,
                        overlayActive: ReadinessDailyPlanOverlayStore.shared.isActive(dayKey: dayKey),
                        dayKey: dayKey,
                        showsConnectHealth: showsConnectOnPlan,
                        connectHealthTitle: viewModel.connectState == .noData
                            ? "Check Apple Health access"
                            : "Connect Apple Health",
                        onConnectHealth: {
                            Task {
                                let outcome = await viewModel.connectAppleHealth(
                                    dataVM: dataVM,
                                    dayKey: dayKey,
                                    userPreferences: userPreferences
                                )
                                switch outcome {
                                case .connected:
                                    break
                                case .presentPermissionGuidance:
                                    healthGuidanceKind = .permissions
                                case .presentUnavailableGuidance:
                                    healthGuidanceKind = .unavailable
                                }
                            }
                        },
                        onUseAdjustedTargets: {
                            ReadinessDailyPlanOverlayStore.shared.accept(todayPlanAdjustment, dayKey: dayKey)
                        },
                        onUsePlannedTargets: {
                            ReadinessDailyPlanOverlayStore.shared.revert(dayKey: dayKey)
                        },
                        flaggedPlannedExercises: DailyAdjustViewModel().buildContext(
                            dataVM: dataVM,
                            readinessScore: viewModel.todayScore,
                            plannedWorkout: plannedWorkout,
                            activeLimitations: trainingLimitationsModel.active
                        ).flaggedPlannedExercises,
                        onSwapFlaggedExercise: { item in
                            _ = LimitationSwapHandoff.requestSwap(
                                for: item,
                                currentVM: currentVM,
                                displayName: { dataVM.displayName(for: $0) },
                                plannedWorkout: plannedWorkout,
                                planRef: plannedPlanRef,
                                openWorkoutSheet: openCurrentWorkoutSheet
                            )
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
                }

                Section("Trends") {
                    if entitlementStore.hasAccess(to: .readinessTrends) {
                        Picker("Range", selection: $trendDays) {
                            Text("7 days").tag(7)
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                        }
                        .pickerStyle(.segmented)
                        ReadinessTrendChartView(scores: viewModel.trendScores)
                            .listRowInsets(EdgeInsets())
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("See how readiness changes over time with Premium.")
                                .font(.subheadline)
                            Button("Unlock readiness trends") { showPaywall = true }
                                .buttonStyle(.borderedProminent)
                                .accessibilityLabel("Unlock readiness trends")
                                .accessibilityHint("Shows Premium subscription options for readiness trends")
                        }
                    }
                }
            } else if viewModel.isLoading {
                Section {
                    ProgressView("Loading readiness…")
                }
            } else {
                Section {
                    Text(viewModel.errorMessage ?? "Readiness data is unavailable.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Readiness")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.refresh(dataVM: dataVM, dayKey: dayKey, userPreferences: userPreferences)
            viewModel.loadTrend(dataVM: dataVM, days: trendDays, endingDayKey: dayKey)
        }
        .onChange(of: trendDays) { _, newValue in
            viewModel.loadTrend(dataVM: dataVM, days: newValue, endingDayKey: dayKey)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(triggerFeature: .readinessTrends, analyticsSource: PaywallSource.readinessDetail.rawValue)
                .environment(entitlementStore)
        }
        .sheet(item: $healthGuidanceKind) { kind in
            HomeAppleHealthPermissionSheet(kind: kind) {
                healthGuidanceKind = nil
            }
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
    }
}

extension ReadinessDetailView {
    fileprivate var todayPlanAdjustment: ReadinessDailyPlanAdjustment {
        ReadinessDailyPlanAdjuster.adjust(
            score: viewModel.todayScore,
            inputs: viewModel.latestInputs,
            completedSessionCount: dataVM.completedSessions.count,
            plannedWorkout: plannedWorkout,
            hasDynamicProgram: dataVM.dynamicProgramState != nil
        )
    }

    fileprivate var plannedWorkout: Workout? {
        guard case .workout(let ref) = dataVM.resolvedScheduleDay(for: Date()) else { return nil }
        return dataVM.userWorkouts.first { $0.id == ref.libraryWorkoutId }
    }

    fileprivate var plannedPlanRef: WorkoutPlanRef? {
        plannedWorkout.map { .workout($0.id) }
    }

    fileprivate var plannedExercises: [WorkoutExercise] {
        plannedWorkout?.exercises ?? []
    }

    fileprivate var showsConnectOnPlan: Bool {
        let basis = todayPlanAdjustment.dataBasis
        return (viewModel.connectState == .connect || viewModel.connectState == .noData)
            && (basis == .trainingLoadOnly || basis == .none)
    }
}

private struct ReadinessComponentRow: View {
    let component: ReadinessComponent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(component.kind.displayTitle, systemImage: component.kind.systemImage)
                .font(.headline)
            Text(component.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if component.isAvailable {
                Text("Component score: \(Int(component.score.rounded()))/100")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if let explanation = component.kind.methodologyExplanation {
                Text(explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                    .accessibilityLabel("How \(component.kind.displayTitle.lowercased()) is calculated")
                    .accessibilityValue(explanation)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Training load — normal") {
    List {
        ReadinessComponentRow(
            component: ReadinessComponent(
                kind: .trainingLoad,
                score: 75,
                weight: 0.15,
                detail: "Normal training load: 10 hard sets in the 72 hours before today, vs a typical 12.",
                isAvailable: true
            )
        )
    }
}

#Preview("Training load — high, dark") {
    List {
        ReadinessComponentRow(
            component: ReadinessComponent(
                kind: .trainingLoad,
                score: 35,
                weight: 0.15,
                detail: "High training load: 28 hard sets in the 72 hours before today, vs a typical 12 — prioritize recovery.",
                isAvailable: true
            )
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Sleep component") {
    List {
        ReadinessComponentRow(
            component: ReadinessComponent(
                kind: .sleep,
                score: 85,
                weight: 0.30,
                detail: "You slept 7h 30m — solid recovery duration.",
                isAvailable: true
            )
        )
    }
}

#Preview("Trend empty") {
    ReadinessTrendChartView(scores: [])
}
