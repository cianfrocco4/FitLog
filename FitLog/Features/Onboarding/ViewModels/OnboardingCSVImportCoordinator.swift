//
//  OnboardingCSVImportCoordinator.swift
//  FitLog
//
//  First-run competitor CSV import: picker → preview → explicit confirm.
//  Nothing is written until the preview Import action.
//

import Foundation
import Observation

struct OnboardingPresentedImportPreview: Identifiable, Equatable {
    let id: UUID
    var preview: CompetitorCSVImportPreview

    init(id: UUID = UUID(), preview: CompetitorCSVImportPreview) {
        self.id = id
        self.preview = preview
    }
}

@Observable
@MainActor
final class OnboardingCSVImportCoordinator {
    var isFileImporterPresented = false
    var presentedPreview: OnboardingPresentedImportPreview?
    var previewErrorMessage: String?
    var previewSelectionEpoch = 0
    var alertMessage: String?
    private(set) var didFinishImport = false
    private(set) var lastImportedSummary: ThirdPartyCSVImportSummary?

    private var pending: PendingFileImport?
    private var preferredUnit: WeightDisplayUnit = .pounds
    private var confirmedUnit: WeightDisplayUnit?
    private var pendingAlertAfterPreview: String?
    private var mappingOverrides: [CSVExerciseMappingOverride] = []
    private var remapStore: any CSVExerciseRemapStoring = UserDefaultsCSVExerciseRemapStore()

    var staysOnOnboarding: Bool { !didFinishImport }

    var hasPendingUnsavedImport: Bool {
        pending != nil && presentedPreview != nil && !didFinishImport
    }

    func beginFileImport() {
        didFinishImport = false
        lastImportedSummary = nil
        alertMessage = nil
        previewErrorMessage = nil
        pendingAlertAfterPreview = nil
        confirmedUnit = nil
        mappingOverrides = []
        isFileImporterPresented = true
    }

    func handleImporterCancellation() {
        isFileImporterPresented = false
        discardPendingPreview()
    }

    func handleImporterFailure(_ error: Error) {
        isFileImporterPresented = false
        discardPendingPreview()
        guard !ReviewPromptSuppressionRecorder.isUserCancellation(error) else { return }
        ReviewPromptSuppressionRecorder.recordUserVisibleError()
        alertMessage = "Import failed: \(error.localizedDescription)"
    }

    func handlePickedFile(
        _ url: URL,
        library: [Exercise],
        existingSessionKeys: Set<String>,
        defaultUnit: WeightDisplayUnit
    ) {
        isFileImporterPresented = false
        do {
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            let format = DataTransferService.inferFormat(from: url) ?? .csv
            // Present after the importer finishes dismissing so the preview sheet is not dropped.
            Task { @MainActor in
                handlePickedData(
                    data,
                    format: format,
                    library: library,
                    existingSessionKeys: existingSessionKeys,
                    defaultUnit: defaultUnit
                )
            }
        } catch {
            pending = nil
            ReviewPromptSuppressionRecorder.recordUserVisibleError()
            alertMessage = "Import failed: \(error.localizedDescription)"
        }
    }

    func handlePickedData(
        _ data: Data,
        format: DataTransferFormat,
        library: [Exercise],
        existingSessionKeys: Set<String>,
        defaultUnit: WeightDisplayUnit
    ) {
        isFileImporterPresented = false
        didFinishImport = false
        lastImportedSummary = nil
        previewErrorMessage = nil

        guard format == .csv else {
            pending = nil
            presentedPreview = nil
            presentFailure(DataTransferError.unsupportedFormat.localizedDescription)
            return
        }

        let thirdPartySource = DataImportPresentation.thirdPartySource(in: data, format: format)
        let detection = DataTransferService.inspectCSVSource(in: data)
        guard thirdPartySource != nil || detection.isAmbiguous else {
            pending = nil
            presentedPreview = nil
            presentFailure(DataTransferError.invalidCSV.localizedDescription)
            return
        }

        preferredUnit = defaultUnit
        confirmedUnit = nil
        mappingOverrides = []
        let initialSource = detection.isAmbiguous ? nil : thirdPartySource
        let unit = previewUnit(for: initialSource)

        pending = PendingFileImport(
            data: data,
            format: format,
            sourceOverride: thirdPartySource,
            weightUnit: unit
        )
        rebuildPreview(
            sourceOverride: initialSource,
            unit: unit,
            library: library,
            existingSessionKeys: existingSessionKeys
        )
        reconcileResolvedSourceUnit(
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    /// Hevy and Strong keep the existing pounds default. Ambiguous or competitor
    /// files use the lifter's display unit so Boostcamp kilogram loads stay kilograms.
    func previewUnit(for source: CSVWorkoutLogSource?) -> WeightDisplayUnit {
        switch source {
        case .strong, .hevy:
            return .pounds
        case .fitbod, .jefit, .boostcamp, .fitlog, nil:
            return preferredUnit
        }
    }

    func changePreviewSource(
        _ source: CSVWorkoutLogSource,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        rebuildPreview(
            sourceOverride: source,
            unit: unitForSourceChange(to: source),
            library: library,
            existingSessionKeys: existingSessionKeys,
            resetMappingOverridesOnSuccess: true
        )
    }

    func bindRemapStore(_ store: any CSVExerciseRemapStoring) {
        remapStore = store
    }

    func acceptSuggestedMapping(
        _ row: CSVExerciseMappingRow,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        guard let id = row.suggestedExerciseID, let name = row.suggestedExerciseName else { return }
        applyMappingOverride(
            importedName: row.importedName,
            decision: .link(exerciseID: id, displayName: name),
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    func remapImportedExercise(
        _ row: CSVExerciseMappingRow,
        to exercise: Exercise,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        applyMappingOverride(
            importedName: row.importedName,
            decision: .link(exerciseID: exercise.id, displayName: exercise.name),
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    func createCustomMapping(
        _ row: CSVExerciseMappingRow,
        name: String,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        applyMappingOverride(
            importedName: row.importedName,
            decision: .createCustom(displayName: name),
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    private func applyMappingOverride(
        importedName: String,
        decision: CSVExerciseMappingDecision,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        let key = ExerciseNameResolution.normalizationKey(importedName)
        mappingOverrides.removeAll {
            ExerciseNameResolution.normalizationKey($0.importedName) == key
        }
        mappingOverrides.append(
            CSVExerciseMappingOverride(importedName: importedName, decision: decision)
        )
        guard let preview = presentedPreview?.preview else { return }
        rebuildPreview(
            sourceOverride: preview.source,
            unit: preview.selectedWeightUnit,
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    func changePreviewWeightUnit(
        _ unit: WeightDisplayUnit,
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        confirmedUnit = unit
        rebuildPreview(
            sourceOverride: presentedPreview?.preview.source,
            unit: unit,
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    private func unitForSourceChange(to source: CSVWorkoutLogSource) -> WeightDisplayUnit {
        switch source {
        case .strong, .hevy:
            return .pounds
        case .fitbod, .jefit, .boostcamp, .fitlog:
            return confirmedUnit ?? preferredUnit
        }
    }

    /// Ambiguous files are previewed before the source is known. Once Strong or
    /// Hevy wins, reparse with the pounds default so plain weights are not scaled.
    private func reconcileResolvedSourceUnit(
        library: [Exercise],
        existingSessionKeys: Set<String>
    ) {
        guard let preview = presentedPreview?.preview else { return }
        let desired = previewUnit(for: preview.source)
        guard preview.selectedWeightUnit != desired else { return }
        rebuildPreview(
            sourceOverride: preview.source,
            unit: desired,
            library: library,
            existingSessionKeys: existingSessionKeys
        )
    }

    func rebuildPreview(
        sourceOverride: CSVWorkoutLogSource?,
        unit: WeightDisplayUnit,
        library: [Exercise],
        existingSessionKeys: Set<String>,
        resetMappingOverridesOnSuccess: Bool = false
    ) {
        guard let pending else { return }
        let overridesForPreview = resetMappingOverridesOnSuccess ? [] : mappingOverrides
        do {
            let preview = try CompetitorCSVImportService.preview(
                data: pending.data,
                library: library,
                existingSessionKeys: existingSessionKeys,
                defaultUnit: unit,
                sourceOverride: sourceOverride,
                mappingOverrides: overridesForPreview,
                remapStore: remapStore
            )
            if resetMappingOverridesOnSuccess {
                mappingOverrides = []
            }
            self.pending?.sourceOverride = preview.source
            self.pending?.weightUnit = unit
            previewErrorMessage = nil
            if let existing = presentedPreview {
                presentedPreview = OnboardingPresentedImportPreview(id: existing.id, preview: preview)
            } else {
                presentedPreview = OnboardingPresentedImportPreview(preview: preview)
            }
        } catch {
            if presentedPreview == nil {
                self.pending = nil
                presentFailure(error.localizedDescription)
            } else {
                previewErrorMessage = "Could not parse the file as that source. The previous preview is unchanged."
                ReviewPromptSuppressionRecorder.recordUserVisibleError()
                previewSelectionEpoch += 1
            }
        }
    }

    func cancelPreview() {
        discardPendingPreview()
    }

    var pendingMappingOverrides: [CSVExerciseMappingOverride] { mappingOverrides }

    func confirmImport(
        apply: (Data, DataTransferFormat, WeightDisplayUnit, CSVWorkoutLogSource?) throws -> DataImportApplyResult
    ) -> Bool {
        guard let pending else { return false }
        self.pending = nil
        presentedPreview = nil
        previewErrorMessage = nil
        do {
            let unit = pending.weightUnit
            let result = try apply(pending.data, pending.format, unit, pending.sourceOverride)
            mappingOverrides = []
            switch result {
            case .fullRestore:
                queueFailureAfterPreview(DataTransferError.unsupportedFormat.localizedDescription)
                return false
            case .thirdParty(let summary):
                lastImportedSummary = summary
                didFinishImport = true
                return true
            }
        } catch {
            ReviewPromptSuppressionRecorder.recordUserVisibleError()
            pendingAlertAfterPreview = "Import failed: \(error.localizedDescription)"
            return false
        }
    }

    /// Show import errors after the preview sheet finishes dismissing so SwiftUI does not drop the alert.
    func presentDeferredImportResult() {
        guard let message = pendingAlertAfterPreview else { return }
        pendingAlertAfterPreview = nil
        alertMessage = message
    }

    private func discardPendingPreview() {
        pending = nil
        presentedPreview = nil
        previewErrorMessage = nil
        mappingOverrides = []
    }

    private func presentFailure(_ description: String) {
        ReviewPromptSuppressionRecorder.recordUserVisibleError()
        alertMessage = formattedFailure(description)
    }

    private func queueFailureAfterPreview(_ description: String) {
        ReviewPromptSuppressionRecorder.recordUserVisibleError()
        pendingAlertAfterPreview = formattedFailure(description)
    }

    private func formattedFailure(_ description: String) -> String {
        if description.hasPrefix("Import failed:") {
            return description
        }
        return "Import failed: \(description)"
    }

    private struct PendingFileImport {
        var data: Data
        var format: DataTransferFormat
        var sourceOverride: CSVWorkoutLogSource?
        var weightUnit: WeightDisplayUnit
    }
}
