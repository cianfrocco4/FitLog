//
//  WorkoutCSVExportControls.swift
//  FitLog
//
//  Shared free CSV export controls for Settings and History.
//

import SwiftUI

struct WorkoutCSVExportSettingsRow: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences

    @State private var shareURL: URL?
    @State private var showFormatPicker = false
    @State private var showShare = false
    @State private var alertMessage: String?

    var body: some View {
        Button {
            showFormatPicker = true
        } label: {
            Label("Export Workouts (CSV)", systemImage: "tablecells")
        }
        .accessibilityLabel("Export Workouts (CSV)")
        .accessibilityHint("Exports logged workouts as a free CSV file")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $showShare) {
            if let shareURL {
                NavigationStack {
                    VStack(spacing: 16) {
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
        dataVM.refreshCompletedSessions()
        do {
            switch try WorkoutCSVExportFileWriter.write(
                sessions: dataVM.completedSessions,
                exercises: dataVM.globalExercises,
                displayUnit: userPreferences.weightDisplayUnit,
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
                alertMessage = "Could not build workout CSV: \(error.localizedDescription)"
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

    var body: some View {
        Menu {
            Button("Export Hevy CSV") { export(.hevy) }
            Button("Export Strong CSV") { export(.strong) }
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .accessibilityLabel("Export Workouts (CSV)")
        .accessibilityHint("Exports logged workouts as a free CSV file")
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $showShare) {
            if let shareURL {
                NavigationStack {
                    VStack(spacing: 16) {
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
        dataVM.refreshCompletedSessions()
        do {
            switch try WorkoutCSVExportFileWriter.write(
                sessions: dataVM.completedSessions,
                exercises: dataVM.globalExercises,
                displayUnit: userPreferences.weightDisplayUnit,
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
            alertMessage = "Could not build workout CSV: \(error.localizedDescription)"
        }
    }
}
