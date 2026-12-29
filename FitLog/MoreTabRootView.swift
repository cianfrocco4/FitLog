//
//  MoreTabRootView.swift
//  FitLog
//
//  Secondary destinations (exercise library, data settings) to keep the tab bar at five items.
//  Personal records and body progress live on History Overview.
//

import SwiftUI

struct MoreTabRootView: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var userPreferences: UserPreferences
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @Environment(ConsistencyLockModel.self) private var consistencyLockModel
    @Environment(EaseBackInRampModel.self) private var easeBackInRampModel
    @Environment(ConservativeTrainingPresetModel.self) private var conservativeTrainingPresetModel
    @Environment(RampInModel.self) private var rampInModel
    @Environment(\.firstRunGuidance) private var firstRunGuidance
    @State private var showAthleteStatus = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showAthleteStatus = true
                    } label: {
                        MoreHairlineRow(
                            title: moreAthleteStatus.moreRowTitle,
                            systemImage: "figure.strengthtraining.traditional",
                            value: moreAthleteStatus.moreRowValue,
                            showsChevron: false
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(moreAthleteStatus.accessibilityLabel)
                    .accessibilityHint(moreAthleteStatus.accessibilityHint)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(FitLogA11yID.moreAthleteStatusRow)
                }
                Section(MoreTabSection.training.title) {
                    NavigationLink {
                        TrainingLimitationsView(
                            exerciseLibrary: dataVM.globalExercises,
                            displayName: { dataVM.resolvedDisplayName(for: $0) }
                        )
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.injuriesAndLimitations,
                            systemImage: "figure.flexibility",
                            value: trainingLimitationsModel.active.isEmpty
                                ? nil
                                : "\(trainingLimitationsModel.active.count)",
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.injuriesAndLimitations)
                    .accessibilityHint(InjuryLimitationCopy.moreRowHint)
                    .accessibilityAddTraits(.isButton)
                    NavigationLink {
                        ConservativeTrainingPresetSettingsView()
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.trainingPresets,
                            systemImage: "figure.cooldown",
                            value: moreTrainingPresetsValue,
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.trainingPresets)
                    .accessibilityHint(ConservativeTrainingPresetCopy.moreRowHint)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(FitLogA11yID.moreTrainingPresetsRow)
                    .onAppear {
                        if rampInModel.isActive {
                            userPreferences.gettingStartedTriedRampIn = true
                        }
                    }
                    NavigationLink {
                        ConsistencyLockView()
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.consistencyLock,
                            systemImage: "lock.rotation",
                            value: ConsistencyLockPresentation.moreRowValue(active: consistencyLockModel.activeLock),
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.consistencyLock)
                    .accessibilityHint(ConsistencyLockCopy.moreRowHint)
                    .accessibilityAddTraits(.isButton)
                    NavigationLink {
                        ExercisesLibraryView()
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.exerciseLibrary,
                            systemImage: "books.vertical",
                            showsChevron: false
                        )
                    }
                    NavigationLink {
                        LoadIncrementsSettingsView(
                            unit: userPreferences.weightDisplayUnit,
                            exercises: dataVM.globalExercises.map { exercise in
                                LoadIncrementExerciseChoice(
                                    id: exercise.id,
                                    name: dataVM.resolvedDisplayName(for: exercise)
                                )
                            }
                        )
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.loadIncrements,
                            systemImage: "plus.forwardslash.minus",
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.loadIncrements)
                    .accessibilityHint(LoadIncrementSettingsPresentation.moreRowHint)
                    .accessibilityAddTraits(.isButton)
                    NavigationLink {
                        RestTimerAlertSettingsView()
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.restTimerAlerts,
                            systemImage: "timer",
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.restTimerAlerts)
                    .accessibilityHint(RestTimerAlertSettingsPresentation.moreRowHint)
                    .accessibilityAddTraits(.isButton)
                    Button {
                        firstRunGuidance?.replayTips(preferences: userPreferences)
                        NotificationCenter.default.post(name: .fitlogReplayFirstRunTips, object: nil)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.replayTips,
                            systemImage: "arrow.counterclockwise",
                            showsChevron: false
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(MoreTabPresentation.replayTips)
                    .accessibilityHint(FirstRunGuidanceCopy.replayTipsHint)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(FitLogA11yID.moreReplayTips)
                }

                Section(MoreTabSection.accountAndPremium.title) {
                    NavigationLink {
                        AccountSettingsView()
                            .environment(dataVM)
                            .environment(currentVM)
                            .environmentObject(authVM)
                            .environment(entitlementStore)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.account,
                            systemImage: "person.crop.circle",
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(MoreTabPresentation.account)
                    .accessibilityHint(
                        authVM.isLoggedIn
                            ? MoreTabPresentation.accountHintSignedIn
                            : MoreTabPresentation.accountHintLocalOnly
                    )
                    NavigationLink {
                        SubscriptionSettingsView()
                            .environmentObject(authVM)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.subscription,
                            systemImage: "sparkles",
                            showsChevron: false
                        )
                    }
                }

                Section(MoreTabSection.data.title) {
                    NavigationLink {
                        DataAndIntegrationsView()
                            .environment(dataVM)
                            .environment(currentVM)
                            .environmentObject(userPreferences)
                            .environmentObject(authVM)
                            .environment(entitlementStore)
                            .environment(trainingLimitationsModel)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.dataAndIntegrations,
                            systemImage: "gearshape",
                            showsChevron: false
                        )
                    }
                    WorkoutCSVExportSettingsRow()
                        .environment(dataVM)
                        .environmentObject(userPreferences)
                }

                Section(MoreTabSection.legal.title) {
                    LegalLinkRow(link: .termsOfUse)
                    LegalLinkRow(link: .privacyPolicy)
                    LegalLinkRow(link: .support)
                    RateWorkoutLogAISettingsLink()
                }
            }
            .listStyle(.plain)
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.large)
            .firstRunTabVisit(.more)
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .sheet(isPresented: $showAthleteStatus) {
                AthleteStatusSummarySheet(
                    presentation: moreAthleteStatus,
                    activeLimitations: trainingLimitationsModel.active,
                    activeLock: consistencyLockModel.activeLock,
                    exerciseLibrary: dataVM.globalExercises,
                    displayName: { dataVM.resolvedDisplayName(for: $0) },
                    onDismiss: { showAthleteStatus = false }
                )
                .environment(trainingLimitationsModel)
                .environment(consistencyLockModel)
                .environment(easeBackInRampModel)
                .environment(conservativeTrainingPresetModel)
                .environment(rampInModel)
            }
        }
    }

    private var moreTrainingPresetsValue: String {
        let rampActive = rampInModel.isActive
        let presetActive = conservativeTrainingPresetModel.isActive
        switch (rampActive, presetActive) {
        case (true, true):
            return "\(RampInCopy.featureTitle) · \(conservativeTrainingPresetModel.kind.displayTitle)"
        case (true, false):
            return RampInCopy.featureTitle
        case (false, true):
            return conservativeTrainingPresetModel.kind.displayTitle
        case (false, false):
            return ConservativeTrainingPresetCopy.offTitle
        }
    }

    private var moreAthleteStatus: AthleteStatusPresentation {
        AthleteStatusPresentation.make(
            activeLimitationCount: trainingLimitationsModel.active.count,
            lockReason: consistencyLockModel.activeLock?.reason
        )
    }
}
