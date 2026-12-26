//
//  DataAndIntegrationsView.swift
//  FitLog
//
//  Hairline Data & Integrations: switching, export, local snapshots, HealthKit, account.
//

import SwiftUI
import UniformTypeIdentifiers

struct DataAndIntegrationsView: View {
    @Environment(DataManager.self) private var dataVM
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @EnvironmentObject private var userPreferences: UserPreferences
    @EnvironmentObject private var authVM: AuthViewModel
    @Environment(EntitlementStore.self) private var entitlementStore
    @Environment(TrainingLimitationsModel.self) private var trainingLimitationsModel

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
    @State private var mappingOverrides: [CSVExerciseMappingOverride] = []
    @State private var showRecoverySheet = false
    @State private var showUndoImportConfirm = false
    @State private var snapshotSummaries: [LocalDataSnapshotMetadata] = []
    @State private var undoableImportSnapshot: LocalDataSnapshotMetadata?
    @State private var priorSessionsForImport: [WorkoutSession] = []
    @State private var importSuccessTick = 0
    @State private var backupSuccessTick = 0
    @State private var showBYOAIExport = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switchSection
                exportSection
                backupsSection
                integrationsSection
                unitsSection
                accountSection
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(FitlogPalette.canvas)
        .navigationTitle("Data & Integrations")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: importSuccessTick)
        .sensoryFeedback(.success, trigger: backupSuccessTick)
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
                library: dataVM.globalExercises,
                errorMessage: previewErrorMessage,
                selectionEpoch: previewSelectionEpoch,
                onChangeSource: { source in
                    rebuildPreview(
                        sourceOverride: source,
                        unit: presented.preview.selectedWeightUnit,
                        resetMappingOverridesOnSuccess: true
                    )
                },
                onChangeWeightUnit: { unit in
                    rebuildPreview(sourceOverride: presented.preview.source, unit: unit)
                },
                onAcceptSuggestion: { row in
                    guard let id = row.suggestedExerciseID, let name = row.suggestedExerciseName else { return }
                    applyMappingOverride(
                        importedName: row.importedName,
                        decision: .link(exerciseID: id, displayName: name)
                    )
                },
                onRemap: { row, exercise in
                    applyMappingOverride(
                        importedName: row.importedName,
                        decision: .link(exerciseID: exercise.id, displayName: exercise.name)
                    )
                },
                onCreateCustom: { row, name in
                    applyMappingOverride(
                        importedName: row.importedName,
                        decision: .createCustom(displayName: name)
                    )
                },
                onImport: {
                    applyPendingImport(deferPresentation: true)
                    presentedPreview = nil
                },
                onCancel: {
                    pendingImport = nil
                    previewErrorMessage = nil
                    mappingOverrides = []
                    presentedPreview = nil
                }
            )
        }
        .sheet(item: $presentedSummary) { presented in
            ThirdPartyCSVImportSummarySheet(
                summary: presented.summary,
                priorSessions: presented.priorSessions,
                displayUnit: userPreferences.weightDisplayUnit,
                undoSnapshot: undoableImportSnapshot,
                onUndoLastImport: {
                    undoLastImport()
                }
            ) {
                presentedSummary = nil
                refreshSnapshots()
            }
        }
        .sheet(isPresented: $showBYOAIExport) {
            BYOAIAnalysisExportSheet(
                sessions: dataVM.completedSessions.filter(\.isCompleted),
                exercises: dataVM.globalExercises,
                displayUnit: userPreferences.weightDisplayUnit,
                activeLimitations: trainingLimitationsModel.active
            )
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

    private var switchSection: some View {
        DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.switchSectionTitle) {
            DataIntegrationsHairlineRow {
                DataIntegrationsHairlineButton(
                    title: DataAndIntegrationsPresentation.switchTitle,
                    detail: DataAndIntegrationsPresentation.switchDetail,
                    systemImage: "square.and.arrow.down"
                ) {
                    showArchiveImporter = true
                }
                .accessibilityIdentifier(FitLogA11yID.dataSwitchToCarbide)
                .accessibilityLabel(DataAndIntegrationsPresentation.switchTitle)
                .accessibilityHint(DataAndIntegrationsPresentation.switchHint)
                .accessibilityAddTraits(.isButton)
            }

            DataIntegrationsHairlineRow {
                DataIntegrationsHairlineButton(
                    title: DataAndIntegrationsPresentation.importBackupTitle,
                    detail: DataAndIntegrationsPresentation.importBackupDetail,
                    systemImage: "externaldrive"
                ) {
                    showArchiveImporter = true
                }
                .accessibilityLabel(DataAndIntegrationsPresentation.importBackupTitle)
                .accessibilityHint(DataAndIntegrationsPresentation.importBackupHint)
                .accessibilityAddTraits(.isButton)
            }

            Text(DataImportPresentation.importSectionCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var exportSection: some View {
        DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.exportSectionTitle) {
            DataIntegrationsHairlineRow {
                WorkoutCSVExportSettingsRow()
                    .environment(dataVM)
                    .environmentObject(userPreferences)
            }

            DataIntegrationsHairlineRow {
                DataIntegrationsHairlineButton(
                    title: BYOAIAnalysisExportPresentation.rowTitle,
                    detail: BYOAIAnalysisExportPresentation.rowDetail,
                    systemImage: "doc.richtext"
                ) {
                    dataVM.refreshCompletedSessions()
                    showBYOAIExport = true
                }
                .accessibilityIdentifier(FitLogA11yID.byoaiExportRow)
                .accessibilityLabel(BYOAIAnalysisExportPresentation.rowTitle)
                .accessibilityHint(BYOAIAnalysisExportPresentation.rowHint)
                .accessibilityAddTraits(.isButton)
            }

            if entitlementStore.hasAccess(to: .dataExport) {
                if let archiveExportURL {
                    DataIntegrationsHairlineRow {
                        ShareLink(item: archiveExportURL) {
                            exportLabel("Share full archive (.fitlog)", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share full archive (.fitlog)")
                    }
                } else {
                    DataIntegrationsHairlineRow {
                        Button {
                            do {
                                archiveExportURL = try dataVM.dataTransferService.writeArchiveExportFile()
                            } catch {
                                presentUserVisibleError("Could not build archive export: \(error.localizedDescription)")
                            }
                        } label: {
                            exportLabel("Prepare full archive (.fitlog)", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Prepare full archive (.fitlog)")
                        .accessibilityAddTraits(.isButton)
                    }
                }

                if let csvExportURL {
                    DataIntegrationsHairlineRow {
                        ShareLink(item: csvExportURL) {
                            exportLabel("Share sessions CSV", systemImage: "tablecells")
                        }
                        .accessibilityLabel("Share sessions CSV")
                    }
                } else {
                    DataIntegrationsHairlineRow {
                        Button {
                            do {
                                csvExportURL = try dataVM.dataTransferService.writeCSVExportFile()
                            } catch {
                                presentUserVisibleError("Could not build CSV export: \(error.localizedDescription)")
                            }
                        } label: {
                            exportLabel("Prepare sessions CSV", systemImage: "tablecells")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Prepare sessions CSV")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            } else {
                DataIntegrationsHairlineRow {
                    Button {
                        showPaywall = true
                    } label: {
                        exportLabel("Unlock export with Premium", systemImage: "lock.fill")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Unlock export with Premium")
                    .accessibilityHint("Opens Premium for the full archive and sessions CSV")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    private var backupsSection: some View {
        let freshness = LocalBackupFreshnessPresentation.label(latest: snapshotSummaries.first?.createdAt)
        return DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.backupsSectionTitle) {
            Text(freshness)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(.vertical, 8)
                .accessibilityIdentifier(FitLogA11yID.dataBackupFreshness)
                .accessibilityLabel(freshness)
                .accessibilityAddTraits(.isHeader)

            DataIntegrationsHairlineRow {
                Button {
                    showRecoverySheet = true
                } label: {
                    HStack {
                        Text(LocalDataSnapshotPresentation.recoveryRowTitle)
                            .font(.body)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer(minLength: 8)
                        Text(
                            LocalDataSnapshotPresentation.recoveryRowValue(
                                count: snapshotSummaries.count,
                                latest: snapshotSummaries.first?.createdAt
                            )
                        )
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalDataSnapshotPresentation.recoveryRowTitle)
                .accessibilityValue(
                    LocalDataSnapshotPresentation.recoveryRowValue(
                        count: snapshotSummaries.count,
                        latest: snapshotSummaries.first?.createdAt
                    )
                )
                .accessibilityHint(LocalDataSnapshotPresentation.recoveryRowHint)
                .accessibilityAddTraits(.isButton)
            }

            if undoableImportSnapshot != nil {
                DataIntegrationsHairlineRow {
                    Button {
                        showUndoImportConfirm = true
                    } label: {
                        exportLabel(LocalDataSnapshotPresentation.undoLastImportTitle, systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalDataSnapshotPresentation.undoLastImportTitle)
                    .accessibilityHint(LocalDataSnapshotPresentation.undoLastImportHint)
                    .accessibilityAddTraits(.isButton)
                }
            }

            DataIntegrationsHairlineRow {
                Button {
                    createManualSnapshot()
                } label: {
                    exportLabel(LocalDataSnapshotPresentation.createSnapshotTitle, systemImage: "externaldrive.badge.plus")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalDataSnapshotPresentation.createSnapshotTitle)
                .accessibilityHint(LocalDataSnapshotPresentation.createSnapshotHint)
                .accessibilityAddTraits(.isButton)
            }

            Text(LocalDataSnapshotPresentation.sectionCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)

            if let note = OfflineFirstConfidencePresentation.copy(for: .dataAndIntegrations) {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note)
                    .accessibilityHint("Explains that core logging stays on this iPhone, while Premium checks and optional Coach features can use the network")
            }
        }
    }

    private var integrationsSection: some View {
        DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.integrationsSectionTitle) {
            Text(DataAndIntegrationsPresentation.healthReadCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.vertical, 8)
                .fixedSize(horizontal: false, vertical: true)

            DataIntegrationsHairlineRow {
                Toggle(
                    "Sync completed workouts to Apple Health",
                    isOn: Binding(
                        get: { dataVM.healthSyncEnabled },
                        set: { dataVM.healthSyncEnabled = $0 }
                    )
                )
                .tint(FitlogPalette.accent)
                .onChange(of: dataVM.healthSyncEnabled) { _, enabled in
                    dataVM.setHealthSyncEnabled(enabled)
                }
                .accessibilityLabel("Sync completed workouts to Apple Health")
                .accessibilityHint("Optional. Writes completed sessions to Apple Health when enabled.")
            }

            Text(dataVM.healthSyncStatusMessage ?? DataAndIntegrationsPresentation.healthWriteCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var unitsSection: some View {
        DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.unitsSectionTitle) {
            DataIntegrationsHairlineRow {
                Picker("Weight display", selection: $userPreferences.weightDisplayUnit) {
                    ForEach(WeightDisplayUnit.allCases) { u in
                        Text(u == .pounds ? "Pounds (lb)" : "Kilograms (kg)").tag(u)
                    }
                }
                .accessibilityLabel("Weight display")
            }
            Text(DataAndIntegrationsPresentation.unitsCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accountSection: some View {
        DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.accountSectionTitle) {
            DataIntegrationsHairlineRow {
                NavigationLink {
                    AccountSettingsView()
                        .environment(dataVM)
                        .environment(currentVM)
                        .environmentObject(authVM)
                        .environment(entitlementStore)
                } label: {
                    MoreHairlineRow(
                        title: DataAndIntegrationsPresentation.accountRowTitle,
                        systemImage: "person.crop.circle",
                        showsChevron: false
                    )
                }
                .accessibilityLabel(DataAndIntegrationsPresentation.accountRowTitle)
                .accessibilityHint(DataAndIntegrationsPresentation.accountRowHint)
            }

            Text(DataAndIntegrationsPresentation.resetCaption)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func exportLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.body)
            .foregroundStyle(FitlogPalette.primaryText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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
                if DataImportPresentation.usesImportPreview(thirdPartySource) || detection.isAmbiguous {
                    mappingOverrides = []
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
        priorSessionsForImport = dataVM.completedSessions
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
                sourceOverride: pendingImport.sourceOverride,
                mappingOverrides: mappingOverrides
            )
            mappingOverrides = []
            refreshSnapshots()
            switch result {
            case .fullRestore:
                celebrateImportSuccess()
                presentImportMessage(DataImportPresentation.restoreCompleteMessage, deferred: deferPresentation)
            case .thirdParty(let summary):
                if deferPresentation {
                    pendingSummaryAfterPreview = summary
                } else {
                    celebrateImportSuccess()
                    presentedSummary = PresentedImportSummary(
                        summary: summary,
                        priorSessions: priorSessionsForImport
                    )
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
            celebrateImportSuccess()
            presentedSummary = PresentedImportSummary(
                summary: summary,
                priorSessions: priorSessionsForImport
            )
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
            backupSuccessTick += 1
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

    private func celebrateImportSuccess() {
        importSuccessTick += 1
    }

    private func applyMappingOverride(importedName: String, decision: CSVExerciseMappingDecision) {
        let key = ExerciseNameResolution.normalizationKey(importedName)
        mappingOverrides.removeAll {
            ExerciseNameResolution.normalizationKey($0.importedName) == key
        }
        mappingOverrides.append(
            CSVExerciseMappingOverride(importedName: importedName, decision: decision)
        )
        guard let preview = presentedPreview?.preview else { return }
        rebuildPreview(sourceOverride: preview.source, unit: preview.selectedWeightUnit)
    }

    private func rebuildPreview(
        sourceOverride: CSVWorkoutLogSource?,
        unit: WeightDisplayUnit,
        resetMappingOverridesOnSuccess: Bool = false
    ) {
        guard let pending = pendingImport else { return }
        let existingKeys = Set(
            dataVM.completedSessions.map {
                DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
            }
        )
        let overridesForPreview = resetMappingOverridesOnSuccess ? [] : mappingOverrides
        do {
            let preview = try CompetitorCSVImportService.preview(
                data: pending.data,
                library: dataVM.globalExercises,
                existingSessionKeys: existingKeys,
                defaultUnit: unit,
                sourceOverride: sourceOverride,
                mappingOverrides: overridesForPreview,
                remapStore: dataVM.dataTransferService.remapStore
            )
            if resetMappingOverridesOnSuccess {
                mappingOverrides = []
            }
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
    let priorSessions: [WorkoutSession]
}

private struct PresentedImportPreview: Identifiable {
    let id: UUID
    let preview: CompetitorCSVImportPreview

    init(id: UUID = UUID(), preview: CompetitorCSVImportPreview) {
        self.id = id
        self.preview = preview
    }
}
