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
}

struct OnboardingFlowView: View {
    @Binding var isPresented: Bool
    /// Called when onboarding ends (including Skip). Use to deep-link into program or workout creation.
    var onPostOnboarding: ((PostOnboardingRoutineAction) -> Void)?

    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page = 0
    @State private var sessionsPerWeek = 3
    @State private var telemetry = OnboardingSessionClock()
    @State private var csvImportCoordinator = OnboardingCSVImportCoordinator()
    @State private var stepCompletedTick = 0
    @State private var selectionTick = 0
    @State private var skipTick = 0

    private enum Page: Int {
        case welcome = 0
        case startChoice = 1
        case weeklyRhythm = 2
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
                            advance(to: .weeklyRhythm)
                        },
                        onLogWorkout: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.logWorkout.rawValue
                            )
                            selectionTick += 1
                            finishWithAction(.homeNewWorkout, path: .logWorkout)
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
                        finishWithAction(.homeProgramBuilder, path: .planWeek)
                    }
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
                onImport: {
                    let imported = csvImport.confirmImport { data, format, unit, source in
                        try dataVM.dataTransferService.importData(
                            data,
                            format: format,
                            strongPlainWeightUnit: unit,
                            sourceOverride: source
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
            let current = dataVM.trainingProgram.sessionsPerWeek
            sessionsPerWeek = min(max(1, current), 7)
            if telemetry.markStarted(now: Date()) {
                AnalyticsService.shared.trackOnboardingStarted()
            }
        }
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
