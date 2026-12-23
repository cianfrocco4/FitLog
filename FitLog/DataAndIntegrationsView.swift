//
//  DataAndIntegrationsView.swift
//  FitLog
//
//  Settings for Apple Health sync and data export/import.
//

import SwiftUI
import UniformTypeIdentifiers

struct DataAndIntegrationsView: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(EntitlementStore.self) private var entitlementStore

    @State private var showArchiveImporter = false
    @State private var showMergeConfirm = false
    @State private var showRestoreConfirm = false
    @State private var showPaywall = false
    @State private var archiveExportURL: URL?
    @State private var csvExportURL: URL?
    @State private var alertMessage: String?
    @State private var pendingImport: PendingFileImport?
    @State private var presentedSummary: PresentedImportSummary?
    @State private var presentedPreview: PresentedImportPreview?
    @State private var pendingSummaryAfterPreview: ThirdPartyCSVImportSummary?
    @State private var pendingAlertAfterPreview: String?
    @State private var previewErrorMessage: String?
    @State private var previewSelectionEpoch = 0
    @State private var showRecoverySheet = false
    @State private var showUndoImportConfirm = false
    @State private var snapshotSummaries: [LocalDataSnapshotMetadata] = []
    @State private var undoableImportSnapshot: LocalDataSnapshotMetadata?

    var body: some View {
        @Bindable var dm = dataVM
        return Form {
            Section("Units") {
                Picker("Weight display", selection: $userPreferences.weightDisplayUnit) {
                    ForEach(WeightDisplayUnit.allCases) { u in
                        Text(u == .pounds ? "Pounds (lb)" : "Kilograms (kg)").tag(u)
                    }
                }
                Text("Workout weights are stored consistently; this only changes labels and step size.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Health") {
                Text("Readiness uses sleep, HRV, and resting heart rate from Apple Health. Workout sync writes completed sessions to Health.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Sync completed workouts to Apple Health", isOn: $dm.healthSyncEnabled)
                    .onChange(of: dataVM.healthSyncEnabled) { _, enabled in
                        dataVM.setHealthSyncEnabled(enabled)
                    }
                if let msg = dataVM.healthSyncStatusMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("When enabled, completed workouts are written to Apple Health.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Export") {
                WorkoutCSVExportSettingsRow()
                    .environment(dataVM)
                    .environmentObject(userPreferences)

                if entitlementStore.hasAccess(to: .dataExport) {
                    if let archiveExportURL {
                        ShareLink(item: archiveExportURL) {
                            Label("Share full archive (.fitlog)", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        Button {
                            do {
                                archiveExportURL = try dataVM.dataTransferService.writeArchiveExportFile()
                            } catch {
                                presentUserVisibleError("Could not build archive export: \(error.localizedDescription)")
                            }
                        } label: {
                            Label("Prepare full archive (.fitlog)", systemImage: "square.and.arrow.up")
                        }
                    }

                    if let csvExportURL {
                        ShareLink(item: csvExportURL) {
                            Label("Share sessions CSV", systemImage: "tablecells")
                        }
                    } else {
                        Button {
                            do {
                                csvExportURL = try dataVM.dataTransferService.writeCSVExportFile()
                            } catch {
                                presentUserVisibleError("Could not build CSV export: \(error.localizedDescription)")
                            }
                        } label: {
                            Label("Prepare sessions CSV", systemImage: "tablecells")
                        }
                    }
                } else {
                    Button {
                        showPaywall = true
                    } label: {
                        Label("Unlock export with Premium", systemImage: "lock.fill")
                    }
                }
            }

            Section("Import") {
                Button {
                    showArchiveImporter = true
                } label: {
                    Label("Import data file", systemImage: "square.and.arrow.down")
                }
                .accessibilityLabel("Import data file")
                .accessibilityHint("Opens a file picker. Hevy, Strong, Fitbod, JEFIT, and Boostcamp CSV files merge history. \(AppBrand.name) files replace data on this device.")
                .accessibilityAddTraits(.isButton)
                Text(DataImportPresentation.importSectionCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(LocalDataSnapshotPresentation.sectionTitle) {
                Button {
                    showRecoverySheet = true
                } label: {
                    LabeledContent(LocalDataSnapshotPresentation.recoveryRowTitle) {
                        Text(
                            LocalDataSnapshotPresentation.recoveryRowValue(
                                count: snapshotSummaries.count,
                                latest: snapshotSummaries.first?.createdAt
                            )
                        )
                        .foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel(LocalDataSnapshotPresentation.recoveryRowTitle)
                .accessibilityValue(
                    LocalDataSnapshotPresentation.recoveryRowValue(
                        count: snapshotSummaries.count,
                        latest: snapshotSummaries.first?.createdAt
                    )
                )
                .accessibilityHint(LocalDataSnapshotPresentation.recoveryRowHint)
                .accessibilityAddTraits(.isButton)

                if undoableImportSnapshot != nil {
                    Button {
                        showUndoImportConfirm = true
                    } label: {
                        Label(LocalDataSnapshotPresentation.undoLastImportTitle, systemImage: "arrow.uturn.backward")
                    }
                    .accessibilityLabel(LocalDataSnapshotPresentation.undoLastImportTitle)
                    .accessibilityHint(LocalDataSnapshotPresentation.undoLastImportHint)
                    .accessibilityAddTraits(.isButton)
                }

                Button {
                    createManualSnapshot()
                } label: {
                    Label(LocalDataSnapshotPresentation.createSnapshotTitle, systemImage: "externaldrive.badge.plus")
                }
                .accessibilityLabel(LocalDataSnapshotPresentation.createSnapshotTitle)
                .accessibilityHint(LocalDataSnapshotPresentation.createSnapshotHint)
                .accessibilityAddTraits(.isButton)

                Text(LocalDataSnapshotPresentation.sectionCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let note = OfflineFirstConfidencePresentation.copy(for: .dataAndIntegrations) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(note)
                        .accessibilityHint("Explains that core logging stays on this iPhone, while Premium checks and optional Coach features can use the network")
                }
            }
        }
        .navigationTitle("Data & Integrations")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshSnapshots)
        .sheet(isPresented: $showPaywall) {
            PaywallView(triggerFeature: .dataExport, analyticsSource: PaywallSource.dataExport.rawValue)
                .environment(entitlementStore)
        }
        .fileImporter(
            isPresented: $showArchiveImporter,
            allowedContentTypes: [.fitlogArchive, .json, .fitlogCSV, .commaSeparatedText]
        ) { result in
            switch result {
            case .success(let url):
                handlePickedFile(url)
            case .failure(let error):
                guard !ReviewPromptSuppressionRecorder.isUserCancellation(error) else { return }
                presentUserVisibleError("Import failed: \(error.localizedDescription)")
            }
        }
        .confirmationDialog(
            DataImportPresentation.mergeConfirmTitle,
            isPresented: $showMergeConfirm,
            titleVisibility: .visible
        ) {
            Button(DataImportPresentation.mergeConfirmAction) {
                applyPendingImport()
            }
            Button("Cancel", role: .cancel) {
                pendingImport = nil
            }
        } message: {
            Text(DataImportPresentation.mergeConfirmMessage(source: pendingImport?.thirdPartySource ?? .hevy))
        }
        .confirmationDialog(
            DataImportPresentation.restoreConfirmTitle,
            isPresented: $showRestoreConfirm,
            titleVisibility: .visible
        ) {
            Button(DataImportPresentation.restoreConfirmAction, role: .destructive) {
                dataVM.rotateBackup()
                applyPendingImport()
            }
            Button("Cancel", role: .cancel) {
                pendingImport = nil
            }
        } message: {
            Text(DataImportPresentation.restoreConfirmMessage)
        }
        .sheet(item: $presentedPreview, onDismiss: presentDeferredImportResult) { presented in
            CompetitorCSVImportPreviewSheet(
                preview: presented.preview,
                errorMessage: previewErrorMessage,
                selectionEpoch: previewSelectionEpoch,
                onChangeSource: { source in
                    rebuildPreview(sourceOverride: source, unit: presented.preview.selectedWeightUnit)
                },
                onChangeWeightUnit: { unit in
                    rebuildPreview(sourceOverride: presented.preview.source, unit: unit)
                },
                onImport: {
                    applyPendingImport(deferPresentation: true)
                    presentedPreview = nil
                },
                onCancel: {
                    pendingImport = nil
                    previewErrorMessage = nil
                    presentedPreview = nil
                }
            )
        }
        .sheet(item: $presentedSummary) { presented in
            ThirdPartyCSVImportSummarySheet(
                summary: presented.summary,
                undoSnapshot: undoableImportSnapshot,
                onUndoLastImport: {
                    undoLastImport()
                }
            ) {
                presentedSummary = nil
                refreshSnapshots()
            }
        }
        .sheet(isPresented: $showRecoverySheet, onDismiss: refreshSnapshots) {
            LocalSnapshotsRecoverySheet(service: dataVM.dataTransferService.localSnapshots) {
                refreshSnapshots()
            }
        }
        .confirmationDialog(
            LocalDataSnapshotPresentation.undoConfirmTitle(),
            isPresented: $showUndoImportConfirm,
            titleVisibility: .visible
        ) {
            Button(LocalDataSnapshotPresentation.undoLastImportTitle, role: .destructive) {
                undoLastImport()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(undoableImportSnapshot.map { LocalDataSnapshotPresentation.undoConfirmMessage(metadata: $0) } ?? "")
        }
        .alert(
            "Data & Integrations",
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

    private func handlePickedFile(_ url: URL) {
        do {
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            let format = DataTransferService.inferFormat(from: url) ?? .json
            let thirdPartySource = DataImportPresentation.thirdPartySource(in: data, format: format)
            pendingImport = PendingFileImport(
                data: data,
                format: format,
                thirdPartySource: thirdPartySource,
                sourceOverride: thirdPartySource,
                weightUnit: thirdPartySource == .strong || thirdPartySource == .hevy
                    ? .pounds
                    : userPreferences.weightDisplayUnit
            )
            // Present after the importer finishes dismissing so the dialog is not dropped.
            Task { @MainActor in
                let detection = DataTransferService.inspectCSVSource(in: data)
                if DataImportPresentation.isCompetitorCSV(thirdPartySource) || detection.isAmbiguous {
                    rebuildPreview(
                        sourceOverride: detection.isAmbiguous ? nil : thirdPartySource,
                        unit: pendingImport?.weightUnit ?? userPreferences.weightDisplayUnit
                    )
                } else if thirdPartySource != nil {
                    showMergeConfirm = true
                } else {
                    showRestoreConfirm = true
                }
            }
        } catch {
            pendingImport = nil
            presentUserVisibleError("Import failed: \(error.localizedDescription)")
        }
    }

    private func applyPendingImport(deferPresentation: Bool = false) {
        guard let pendingImport else { return }
        self.pendingImport = nil
        do {
            let unit: WeightDisplayUnit
            switch pendingImport.sourceOverride {
            case .strong, .hevy, .fitlog, nil:
                unit = .pounds
            case .fitbod, .jefit, .boostcamp:
                unit = pendingImport.weightUnit
            }
            let result = try dataVM.dataTransferService.importData(
                pendingImport.data,
                format: pendingImport.format,
                strongPlainWeightUnit: unit,
                sourceOverride: pendingImport.sourceOverride
            )
            refreshSnapshots()
            switch result {
            case .fullRestore:
                presentImportMessage(DataImportPresentation.restoreCompleteMessage, deferred: deferPresentation)
            case .thirdParty(let summary):
                if deferPresentation {
                    pendingSummaryAfterPreview = summary
                } else {
                    presentedSummary = PresentedImportSummary(summary: summary)
                }
            }
        } catch {
            ReviewPromptSuppressionRecorder.recordUserVisibleError()
            presentImportMessage("Import failed: \(error.localizedDescription)", deferred: deferPresentation)
        }
    }

    private func presentUserVisibleError(_ message: String) {
        ReviewPromptSuppressionRecorder.recordUserVisibleError()
        alertMessage = message
    }

    private func presentImportMessage(_ message: String, deferred: Bool) {
        if deferred {
            pendingAlertAfterPreview = message
        } else {
            alertMessage = message
        }
    }

    private func presentDeferredImportResult() {
        if let summary = pendingSummaryAfterPreview {
            pendingSummaryAfterPreview = nil
            presentedSummary = PresentedImportSummary(summary: summary)
        }
        if let message = pendingAlertAfterPreview {
            pendingAlertAfterPreview = nil
            alertMessage = message
        }
        refreshSnapshots()
    }

    private func refreshSnapshots() {
        snapshotSummaries = dataVM.dataTransferService.localSnapshots.listSnapshots()
        undoableImportSnapshot = dataVM.dataTransferService.localSnapshots.undoablePreImportSnapshot()
    }

    private func createManualSnapshot() {
        do {
            _ = try dataVM.dataTransferService.localSnapshots.createManualSnapshot()
            refreshSnapshots()
        } catch {
            presentUserVisibleError("Could not create a snapshot: \(error.localizedDescription)")
        }
    }

    private func undoLastImport() {
        do {
            try dataVM.dataTransferService.localSnapshots.undoLastImport()
            refreshSnapshots()
            alertMessage = "Last import undone. Your pre-import data is restored."
        } catch {
            presentUserVisibleError("Could not undo the last import: \(error.localizedDescription)")
        }
    }

    private func rebuildPreview(sourceOverride: CSVWorkoutLogSource?, unit: WeightDisplayUnit) {
        guard let pending = pendingImport else { return }
        let existingKeys = Set(
            dataVM.completedSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
        do {
            let preview = try CompetitorCSVImportService.preview(
                data: pending.data,
                library: dataVM.globalExercises,
                existingSessionKeys: existingKeys,
                defaultUnit: unit,
                sourceOverride: sourceOverride
            )
            pendingImport?.sourceOverride = preview.source
            pendingImport?.weightUnit = unit
            previewErrorMessage = nil
            if let existing = presentedPreview {
                presentedPreview = PresentedImportPreview(id: existing.id, preview: preview)
            } else {
                presentedPreview = PresentedImportPreview(preview: preview)
            }
        } catch {
            if presentedPreview == nil {
                pendingImport = nil
                presentUserVisibleError("Import failed: \(error.localizedDescription)")
            } else {
                previewErrorMessage = "Could not parse the file as that source. The previous preview is unchanged."
                ReviewPromptSuppressionRecorder.recordUserVisibleError()
                previewSelectionEpoch += 1
            }
        }
    }
}

private struct PendingFileImport {
    var data: Data
    var format: DataTransferFormat
    var thirdPartySource: CSVWorkoutLogSource?
    var sourceOverride: CSVWorkoutLogSource?
    var weightUnit: WeightDisplayUnit
}

private struct PresentedImportSummary: Identifiable {
    let id = UUID()
    let summary: ThirdPartyCSVImportSummary
}

private struct PresentedImportPreview: Identifiable {
    let id: UUID
    let preview: CompetitorCSVImportPreview

    init(id: UUID = UUID(), preview: CompetitorCSVImportPreview) {
        self.id = id
        self.preview = preview
    }
}
