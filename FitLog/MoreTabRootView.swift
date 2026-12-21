//
//  MoreTabRootView.swift
//  FitLog
//
//  Secondary destinations (exercise library, data settings) to keep the tab bar at five items.
//

import SwiftUI

struct MoreTabRootView: View {
    @Environment(DataManager.self) var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @EnvironmentObject var userPreferences: UserPreferences
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel

    var body: some View {
        NavigationStack {
            List {
                Section(MoreTabSection.progress.title) {
                    NavigationLink {
                        PersonalRecordsView()
                            .environment(dataVM)
                            .environmentObject(userPreferences)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.personalRecords,
                            systemImage: "trophy.fill",
                            showsChevron: false
                        )
                    }
                    NavigationLink {
                        BodyMeasurementsView()
                            .environment(dataVM)
                            .environmentObject(userPreferences)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.bodyMeasurements,
                            systemImage: "figure.stand",
                            showsChevron: false
                        )
                    }
                    NavigationLink {
                        ProgressPhotosView()
                            .environment(dataVM)
                    } label: {
                        MoreHairlineRow(
                            title: MoreTabPresentation.progressPhotos,
                            systemImage: "photo.on.rectangle.angled",
                            showsChevron: false
                        )
                    }
                }

                Section(MoreTabSection.training.title) {
                    NavigationLink {
                        TrainingLimitationsView(exerciseLibrary: dataVM.globalExercises)
                    } label: {
                        MoreHairlineRow(
                            title: LimitationCopy.settingsRowTitle,
                            systemImage: "figure.flexibility",
                            value: trainingLimitationsModel.active.isEmpty
                                ? nil
                                : "\(trainingLimitationsModel.active.count)",
                            showsChevron: false
                        )
                    }
                    .accessibilityLabel(LimitationCopy.settingsRowTitle)
                    .accessibilityHint("Opens saved training limitations and movement preferences")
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
                            .environmentObject(userPreferences)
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
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
        }
    }
}
