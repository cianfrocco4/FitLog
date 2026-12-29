//
//  SplitBuilderView.swift
//  FitLog
//
//  Presents the program builder entry (Guided Coach, Templates, or Advanced Builder).
//

import SwiftUI

struct SplitBuilderView: View {
    /// When set, opens the wizard on the review step with this program loaded (edit / re-apply).
    var hydrateFromState: DynamicProgramState? = nil
    /// When set, loads this saved split into the editor.
    var hydrateSplitPresetId: UUID? = nil
    /// Optional override for dismissing the full builder sheet. Defaults to environment `dismiss`.
    var onDismissBuilder: (() -> Void)? = nil

    @Environment(DataManager.self) private var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @EnvironmentObject private var aiService: AIService
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fitlogRootTabSelection) private var rootTabSelection
    @Environment(\.fitlogAISplitCoachPrefill) private var coachPrefill
    @Environment(\.firstRunGuidance) private var firstRunGuidance

    private func dismissBuilderSheet() {
        if let onDismissBuilder {
            onDismissBuilder()
        } else {
            dismiss()
        }
    }

    @State private var viewModel = DynamicProgramBuilderViewModel()
    @State private var didMergeCoachPrefill = false
    @State private var didHydrateFromSavedState = false
    @State private var didHydrateSplitPreset = false
    @State private var confirmDiscardUnsavedProgram = false

    var body: some View {
        NavigationStack {
            Group {
                if ProgramBuilderSplitHydration.opensEditor(
                    hydrateFromState: hydrateFromState != nil,
                    hydrateSplitPresetId: hydrateSplitPresetId
                ) {
                    DynamicProgramBuilderView(
                        viewModel: viewModel,
                        isDirectEditorRoot: true,
                        onDismissBuilder: dismissBuilderSheet
                    )
                } else {
                    ProgramBuilderEntryView(viewModel: viewModel, onDismissBuilder: dismissBuilderSheet)
                }
            }
            .environment(dataVM)
            .environment(currentVM)
            .environmentObject(aiService)
            .environment(\.fitlogRootTabSelection, rootTabSelection)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        if viewModel.hasUnsavedProgramChanges {
                            confirmDiscardUnsavedProgram = true
                        } else {
                            dismissBuilderSheet()
                        }
                    }
                    .carbideToolbarTextButton()
                    .accessibilityHint(
                        viewModel.hasUnsavedProgramChanges
                            ? "Asks before discarding unsaved program changes"
                            : "Closes the program builder"
                    )
                }
            }
            .interactiveDismissDisabled(viewModel.hasUnsavedProgramChanges)
            .confirmationDialog(
                "Discard unsaved changes?",
                isPresented: $confirmDiscardUnsavedProgram,
                titleVisibility: .visible
            ) {
                Button("Discard changes", role: .destructive) {
                    dismissBuilderSheet()
                }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("This program has changes that are not in your Plan. Closing now discards them.")
            }
            .onAppear {
                userPreferences.gettingStartedTriedPlan = true
                firstRunGuidance?.blockingSheetPresented = true
                if !didHydrateFromSavedState, let snapshot = hydrateFromState {
                    didHydrateFromSavedState = true
                    viewModel.hydrate(from: snapshot)
                }
                if !didHydrateSplitPreset, let presetId = hydrateSplitPresetId {
                    didHydrateSplitPreset = true
                    viewModel.bootstrapFromContext(dataManager: dataVM)
                    if let preset = dataVM.loadSplitPresets().first(where: { $0.presetId == presetId }) {
                        let domain = dataVM.splitPresetDomain(preset)
                        viewModel.applySavedPreset(
                            name: domain.name,
                            days: domain.days,
                            sessionsPerWeek: domain.sessionsPerWeek,
                            preferredWeekdays: domain.preferredWeekdays
                        )
                    }
                }
                guard !didMergeCoachPrefill else { return }
                if let prefill = coachPrefill?.trimmingCharacters(in: .whitespacesAndNewlines), !prefill.isEmpty {
                    didMergeCoachPrefill = true
                    let existing = viewModel.request.splitInput.additionalNotes
                    viewModel.request.splitInput.additionalNotes = existing.isEmpty ? prefill : "\(existing)\n\(prefill)"
                }
            }
        }
    }
}

/// Save-to-Plan alert actions for the full builder sheet.
enum ProgramBuilderSavedAlertAction {
    static func perform(
        viewPlan: Bool,
        selectPlanTab: () -> Void,
        dismissBuilder: () -> Void
    ) {
        if viewPlan {
            selectPlanTab()
        }
        dismissBuilder()
    }
}
