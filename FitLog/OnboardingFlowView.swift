//
//  OnboardingFlowView.swift
//  FitLog
//

import SwiftUI
import UniformTypeIdentifiers

enum PostOnboardingRoutineAction: Equatable {
    case none
    case homeProgramBuilder
    case homeNewWorkout
    /// Imported competitor history during first-run. Land on Home without the empty-state tour.
    case homeImportedHistory
    /// Day-1 workout is scheduled; land on Home with it in the hero.
    case homeDay1Ready
    /// Day-1 workout is scheduled; start it as soon as onboarding dismisses.
    case homeStartDay1Workout(UUID)
}

struct OnboardingFlowView: View {
    @Binding var isPresented: Bool
    /// Called when onboarding ends (including Skip). Use to deep-link into program or workout creation.
    var onPostOnboarding: ((PostOnboardingRoutineAction) -> Void)?

    @Environment(DataManager.self) private var dataVM
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page = 0
    @State private var sessionsPerWeek = 3
    @State private var telemetry = OnboardingSessionClock()
    @State private var csvImportCoordinator = OnboardingCSVImportCoordinator()
    @State private var stepCompletedTick = 0
    @State private var selectionTick = 0
    @State private var skipTick = 0
    @State private var startingPath: OnboardingStartingPath = .planWeek
    @State private var acheDrafts: [OnboardingAcheDraft] = []
    @State private var skippedAches = false

    private enum Page: Int {
        case welcome = 0
        case startChoice = 1
        case weeklyRhythm = 2
        case aches = 3
        case day1Preview = 4
    }

    var body: some View {
        @Bindable var csvImport = csvImportCoordinator
        NavigationStack {
            Group {
                switch Page(rawValue: page) ?? .welcome {
                case .welcome:
                    OnboardingWelcomeView {
                        AnalyticsService.shared.trackOnboardingStepCompleted(
                            step: OnboardingTelemetryStep.welcome.rawValue
                        )
                        stepCompletedTick += 1
                        advance(to: .startChoice)
                    }
                case .startChoice:
                    OnboardingStartChoiceView(
                        onPlanWeek: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.planWeek.rawValue
                            )
                            selectionTick += 1
                            startingPath = .planWeek
                            advance(to: .weeklyRhythm)
                        },
                        onLogWorkout: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.logWorkout.rawValue
                            )
                            selectionTick += 1
                            startingPath = .logWorkout
                            advance(to: .aches)
                        },
                        onSwitchingApps: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.csvImport.rawValue
                            )
                            selectionTick += 1
                            csvImport.beginFileImport()
                        },
                        onExplore: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.explore.rawValue
                            )
                            selectionTick += 1
                            finishWithAction(.none, path: .explore)
                        }
                    )
                case .weeklyRhythm:
                    OnboardingWeeklyRhythmView(
                        sessionsPerWeek: $sessionsPerWeek,
                        onSelectionChanged: { selectionTick += 1 }
                    ) {
                        AnalyticsService.shared.trackOnboardingStepCompleted(
                            step: OnboardingTelemetryStep.weeklyRhythm.rawValue
                        )
                        stepCompletedTick += 1
                        startingPath = .planWeek
                        advance(to: .aches)
                    }
                case .aches:
                    OnboardingAchesView(
                        drafts: $acheDrafts,
                        onSelectionChanged: { selectionTick += 1 },
                        onSkip: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.naggingAches.rawValue
                            )
                            skipTick += 1
                            skippedAches = true
                            acheDrafts = []
                            advance(to: .day1Preview)
                        },
                        onContinue: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.naggingAches.rawValue
                            )
                            stepCompletedTick += 1
                            skippedAches = false
                            advance(to: .day1Preview)
                        }
                    )
                case .day1Preview:
                    OnboardingDay1PreviewView(
                        preview: currentDay1Preview,
                        onStartNow: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.day1Preview.rawValue
                            )
                            stepCompletedTick += 1
                            finishDay1(choice: .startNow)
                        },
                        onLater: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.day1Preview.rawValue
                            )
                            selectionTick += 1
                            finishDay1(choice: .later)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .carbideScreen()
            .navigationTitle(page == Page.welcome.rawValue ? "" : "Get started")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") {
                        skipTick += 1
                        finishWithAction(.none, path: .skip)
                    }
                    .accessibilityIdentifier("onboarding.skip")
                    .accessibilityLabel("Skip")
                    .accessibilityHint("Skips setup and opens Home")
                    .accessibilityAddTraits(.isButton)
                        .carbideToolbarTextButton()
                }
            }
        }
        .sensoryFeedback(.success, trigger: stepCompletedTick)
        .sensoryFeedback(.selection, trigger: selectionTick)
        .sensoryFeedback(.selection, trigger: skipTick)
        .fileImporter(
            isPresented: $csvImport.isFileImporterPresented,
            allowedContentTypes: [.commaSeparatedText, .fitlogCSV]
        ) { result in
            switch result {
            case .success(let url):
                csvImport.handlePickedFile(
                    url,
                    library: dataVM.globalExercises,
                    existingSessionKeys: existingImportedSessionKeys,
                    defaultUnit: userPreferences.weightDisplayUnit
                )
            case .failure(let error):
                csvImport.handleImporterFailure(error)
            }
        }
        .sheet(item: $csvImport.presentedPreview, onDismiss: {
            if csvImport.staysOnOnboarding {
                csvImport.cancelPreview()
            }
            csvImport.presentDeferredImportResult()
        }) { presented in
            CompetitorCSVImportPreviewSheet(
                preview: presented.preview,
                library: dataVM.globalExercises,
                errorMessage: csvImport.previewErrorMessage,
                selectionEpoch: csvImport.previewSelectionEpoch,
                onChangeSource: { source in
                    csvImport.changePreviewSource(
                        source,
                        library: dataVM.globalExercises,
                        existingSessionKeys: existingImportedSessionKeys
                    )
                },
                onChangeWeightUnit: { unit in
                    csvImport.changePreviewWeightUnit(
                        unit,
                        library: dataVM.globalExercises,
                        existingSessionKeys: existingImportedSessionKeys
                    )
                },
                onAcceptSuggestion: { row in
                    csvImport.acceptSuggestedMapping(
                        row,
                        library: dataVM.globalExercises,
                        existingSessionKeys: existingImportedSessionKeys
                    )
                },
                onRemap: { row, exercise in
                    csvImport.remapImportedExercise(
                        row,
                        to: exercise,
                        library: dataVM.globalExercises,
                        existingSessionKeys: existingImportedSessionKeys
                    )
                },
                onCreateCustom: { row, name in
                    csvImport.createCustomMapping(
                        row,
                        name: name,
                        library: dataVM.globalExercises,
                        existingSessionKeys: existingImportedSessionKeys
                    )
                },
                onImport: {
                    let overrides = csvImport.pendingMappingOverrides
                    let imported = csvImport.confirmImport { data, format, unit, source in
                        try dataVM.dataTransferService.importData(
                            data,
                            format: format,
                            strongPlainWeightUnit: unit,
                            sourceOverride: source,
                            mappingOverrides: overrides
                        )
                    }
                    if imported {
                        stepCompletedTick += 1
                        finishAfterCSVImport()
                    }
                },
                onCancel: {
                    csvImport.cancelPreview()
                }
            )
        }
        .alert(
            "Import",
            isPresented: Binding(
                get: { csvImport.alertMessage != nil },
                set: { if !$0 { csvImport.alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(csvImport.alertMessage ?? "")
        }
        .onAppear {
            csvImport.bindRemapStore(dataVM.dataTransferService.remapStore)
            let current = dataVM.trainingProgram.sessionsPerWeek
            sessionsPerWeek = min(max(1, current), 7)
            if telemetry.markStarted(now: Date()) {
                AnalyticsService.shared.trackOnboardingStarted()
            }
        }
    }

    private var pendingLimitations: [TrainingLimitation] {
        OnboardingAchesLimitationFactory.limitations(
            from: acheDrafts,
            skipping: skippedAches
        )
    }

    private var currentDay1Preview: OnboardingDay1Preview {
        OnboardingDay1PreviewFactory.make(
            path: startingPath,
            sessionsPerWeek: sessionsPerWeek,
            library: dataVM.globalExercises,
            limitations: pendingLimitations
        )
    }

    private var existingImportedSessionKeys: Set<String> {
        Set(
            dataVM.completedSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
    }

    private func advance(to page: Page) {
        if reduceMotion {
            self.page = page.rawValue
        } else {
            withAnimation { self.page = page.rawValue }
        }
    }

    private func finishAfterCSVImport() {
        finishWithAction(
            OnboardingCSVImportContinuation.postAction,
            path: OnboardingCSVImportContinuation.completionPath
        )
    }

    private func finishDay1(choice: OnboardingDay1FinishChoice) {
        persistPendingLimitations()
        let preview = currentDay1Preview
        let handoff = OnboardingDay1PreviewFactory.handoff(path: startingPath, finish: choice)
        let day1ID = materializeDay1IfNeeded(preview: preview, handoff: handoff)
        let completionPath: OnboardingCompletionPath = startingPath == .logWorkout ? .logWorkout : .planWeek
        if handoff.startWorkoutImmediately, let day1ID {
            finishWithAction(.homeStartDay1Workout(day1ID), path: completionPath)
        } else if handoff.pinTodayOnHomeHero {
            finishWithAction(.homeDay1Ready, path: completionPath)
        } else {
            finishWithAction(.none, path: completionPath)
        }
    }

    private func persistPendingLimitations() {
        for limitation in pendingLimitations {
            trainingLimitationsModel.upsert(limitation)
        }
    }

    @discardableResult
    private func materializeDay1IfNeeded(
        preview: OnboardingDay1Preview,
        handoff: OnboardingDay1HandoffState
    ) -> UUID? {
        guard handoff.persistReadyWorkout else { return nil }
        var createdIDs: [UUID] = []
        for draft in preview.cycleWorkouts {
            let name = dataVM.uniqueWorkoutName(draft.name)
            let id = dataVM.createWorkout(name: name)
            for exercise in draft.exercises {
                guard let libraryExercise = dataVM.globalExercises.first(where: { $0.id == exercise.exerciseID }),
                      let workout = dataVM.workout(id: id)
                else { continue }
                let sets = min(max(1, exercise.sets), 10)
                let reps = exercise.reps.trimmingCharacters(in: .whitespacesAndNewlines)
                _ = dataVM.addExercise(
                    to: workout,
                    exercise: libraryExercise,
                    recommendedSets: sets,
                    recommendedReps: reps.isEmpty ? "8-12" : reps,
                    configurationFields: [],
                    recommendedConfigBySet: Array(repeating: [:], count: sets)
                )
            }
            createdIDs.append(id)
        }
        guard let day1ID = createdIDs.first else { return nil }
        dataVM.applyTrainingProgramSuggestion(
            cycleWorkoutIds: createdIDs,
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: OnboardingDay1PreviewFactory.preferredWeekdays(for: sessionsPerWeek),
            anchorDate: Date()
        )
        if handoff.pinTodayOnHomeHero {
            dataVM.setTrainingDayOverride(
                dayKey: TrainingProgramState.dayKey(for: Date()),
                intent: .workout,
                planRef: .workout(day1ID)
            )
        }
        return day1ID
    }

    private func finishWithAction(_ action: PostOnboardingRoutineAction, path: OnboardingCompletionPath) {
        dataVM.setTrainingSessionsPerWeek(sessionsPerWeek)
        userPreferences.markOnboardingComplete()
        AnalyticsService.shared.trackOnboardingCompleted(
            path: path,
            duration: telemetry.elapsed(now: Date())
        )
        onPostOnboarding?(action)
        isPresented = false
    }
}

#Preview("Welcome") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
}
