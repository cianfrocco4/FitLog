//
//  WorkoutCSVExportControls.swift
//  FitLog
//
//  Shared free CSV export controls for Settings and History.
//  No PremiumGate, paywall, or EntitlementStore checks.
//

import SwiftUI

struct WorkoutCSVExportSettingsRow: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences

    @State private var shareURL: URL?
    @State private var showFormatPicker = false
    @State private var showShare = false
    @State private var alertMessage: String?
    @State private var isExporting = false

    var body: some View {
        Button {
            showFormatPicker = true
        } label: {
            HStack {
                Label("Export Workouts (CSV)", systemImage: "tablecells")
                if isExporting {
                    Spacer()
                    ProgressView()
                        .accessibilityHidden(true)
                }
            }
        }
        .disabled(isExporting)
        .accessibilityLabel("Export Workouts (CSV)")
        .accessibilityHint("Exports logged workouts as a free CSV file")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExporting ? "Exporting" : "")
        .sheet(isPresented: $showShare) {
            if let shareURL {
                NavigationStack {
                    VStack(spacing: CarbideSpacing.md) {
                        ShareLink(item: shareURL) {
                            Label("Share Workouts CSV", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel("Share Workouts CSV")
                        .accessibilityHint("Opens the share sheet for the exported workout CSV")
                    }
                    .padding()
                    .navigationTitle("Export Workouts")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showShare = false }
                                .carbideToolbarTextButton()
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .confirmationDialog(
            "Export Workouts (CSV)",
            isPresented: $showFormatPicker,
            titleVisibility: .visible
        ) {
            Button("Hevy CSV") { export(.hevy) }
            Button("Strong CSV") { export(.strong) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Free export of your logged workouts. Weights use your current display unit.")
        }
        .alert(
            "Export Workouts",
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func export(_ format: WorkoutCSVExportFormat) {
        guard !isExporting else { return }
        isExporting = true
        dataVM.refreshCompletedSessions()
        let sessions = dataVM.completedSessions
        let exercises = dataVM.globalExercises
        let displayUnit = userPreferences.weightDisplayUnit
        Task {
            defer { isExporting = false }
            do {
                switch try await WorkoutCSVExportFileWriter.writeInBackground(
                    sessions: sessions,
                    exercises: exercises,
                    displayUnit: displayUnit,
                    format: format
                ) {
                case .empty:
                    shareURL = nil
                    showShare = false
                    presentAfterDialog {
                        alertMessage = WorkoutCSVExportFileWriter.emptyStateMessage
                    }
                case .ready(let url):
                    shareURL = url
                    presentAfterDialog {
                        showShare = true
                    }
                }
            } catch {
                shareURL = nil
                showShare = false
                presentAfterDialog {
                    ReviewPromptSuppressionRecorder.recordUserVisibleError()
                    alertMessage = "Could not build workout CSV: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Confirmation dialogs must finish dismissing before a sheet or alert can present.
    private func presentAfterDialog(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            action()
        }
    }
}

struct WorkoutCSVExportToolbarButton: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences

    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var alertMessage: String?
    @State private var isExporting = false

    var body: some View {
        Menu {
            Button("Export Hevy CSV") { export(.hevy) }
            Button("Export Strong CSV") { export(.strong) }
        } label: {
            if isExporting {
                ProgressView()
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .disabled(isExporting)
        .accessibilityLabel("Export Workouts (CSV)")
        .accessibilityHint("Exports logged workouts as a free CSV file")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExporting ? "Exporting" : "")
        .sheet(isPresented: $showShare) {
            if let shareURL {
                NavigationStack {
                    VStack(spacing: CarbideSpacing.md) {
                        ShareLink(item: shareURL) {
                            Label("Share Workouts CSV", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel("Share Workouts CSV")
                    }
                    .padding()
                    .navigationTitle("Export Workouts")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showShare = false }
                                .carbideToolbarTextButton()
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .alert(
            "Export Workouts",
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func export(_ format: WorkoutCSVExportFormat) {
        guard !isExporting else { return }
        isExporting = true
        dataVM.refreshCompletedSessions()
        let sessions = dataVM.completedSessions
        let exercises = dataVM.globalExercises
        let displayUnit = userPreferences.weightDisplayUnit
        Task {
            defer { isExporting = false }
            do {
                switch try await WorkoutCSVExportFileWriter.writeInBackground(
                    sessions: sessions,
                    exercises: exercises,
                    displayUnit: displayUnit,
                    format: format
                ) {
                case .empty:
                    shareURL = nil
                    showShare = false
                    alertMessage = WorkoutCSVExportFileWriter.emptyStateMessage
                case .ready(let url):
                    shareURL = url
                    showShare = true
                }
            } catch {
                shareURL = nil
                showShare = false
                ReviewPromptSuppressionRecorder.recordUserVisibleError()
                alertMessage = "Could not build workout CSV: \(error.localizedDescription)"
            }
        }
    }
}
