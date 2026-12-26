//
//  CompetitorCSVImportPreviewSheet.swift
//  FitLog
//
//  Import Preview & Validation for Hevy, Strong, Fitbod, JEFIT, and Boostcamp CSVs.
//  Dark canvas, 1pt hairline cards, exercise mapping, one-tap Import CTA.
//

import SwiftUI

struct CompetitorCSVImportPreviewSheet: View {
    let preview: CompetitorCSVImportPreview
    var library: [Exercise] = []
    var errorMessage: String? = nil
    var selectionEpoch: Int = 0
    var onChangeSource: (CSVWorkoutLogSource) -> Void = { _ in }
    var onChangeWeightUnit: (WeightDisplayUnit) -> Void = { _ in }
    var onAcceptSuggestion: (CSVExerciseMappingRow) -> Void = { _ in }
    var onRemap: (CSVExerciseMappingRow, Exercise) -> Void = { _, _ in }
    var onCreateCustom: (CSVExerciseMappingRow, String) -> Void = { _, _ in }
    var onImport: () -> Void
    var onCancel: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var warningsExpanded = false
    @State private var selectedSource: CSVWorkoutLogSource
    @State private var selectedUnit: WeightDisplayUnit
    @State private var didImport = false
    @State private var remapTarget: CSVExerciseMappingRow?
    @State private var customTarget: CSVExerciseMappingRow?

    init(
        preview: CompetitorCSVImportPreview,
        library: [Exercise] = [],
        errorMessage: String? = nil,
        selectionEpoch: Int = 0,
        onChangeSource: @escaping (CSVWorkoutLogSource) -> Void = { _ in },
        onChangeWeightUnit: @escaping (WeightDisplayUnit) -> Void = { _ in },
        onAcceptSuggestion: @escaping (CSVExerciseMappingRow) -> Void = { _ in },
        onRemap: @escaping (CSVExerciseMappingRow, Exercise) -> Void = { _, _ in },
        onCreateCustom: @escaping (CSVExerciseMappingRow, String) -> Void = { _, _ in },
        onImport: @escaping () -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.preview = preview
        self.library = library
        self.errorMessage = errorMessage
        self.selectionEpoch = selectionEpoch
        self.onChangeSource = onChangeSource
        self.onChangeWeightUnit = onChangeWeightUnit
        self.onAcceptSuggestion = onAcceptSuggestion
        self.onRemap = onRemap
        self.onCreateCustom = onCreateCustom
        self.onImport = onImport
        self.onCancel = onCancel
        _selectedSource = State(initialValue: preview.source)
        _selectedUnit = State(initialValue: preview.selectedWeightUnit)
    }

    private var presentation: CompetitorCSVImportPreviewPresentation {
        CompetitorCSVImportPreviewPresentation(preview: preview)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let errorMessage, !errorMessage.isEmpty {
                        previewErrorCard(errorMessage)
                    }
                    if presentation.showsSourcePicker {
                        sourcePicker
                    }
                    if presentation.needsWeightUnitChoice {
                        unitPicker
                    }
                    statsCard
                    if presentation.showsMapping {
                        mappingSection
                    }
                    if presentation.showsDuplicates {
                        duplicateCard
                    }
                    if presentation.showsSkippedRows {
                        skippedCard
                    }
                    if presentation.showsWarnings {
                        warningsCard
                    }
                    importButton
                }
                .padding(20)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(DataImportPresentation.previewCancelAction) { cancel() }
                        .accessibilityHint("Closes the import preview without changing history")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(item: $remapTarget) { row in
            CSVExerciseRemapPickerSheet(
                importedName: row.importedName,
                library: library,
                onSelect: { exercise in
                    onRemap(row, exercise)
                }
            )
        }
        .sheet(item: $customTarget) { row in
            CSVExerciseCreateCustomSheet(
                importedName: row.decision.isCustom ? row.resolvedDisplayName : row.importedName,
                onCreate: { name in
                    onCreateCustom(row, name)
                }
            )
        }
        .onChange(of: preview.source) { _, newValue in
            selectedSource = newValue
        }
        .onChange(of: preview.selectedWeightUnit) { _, newValue in
            selectedUnit = newValue
        }
        .onChange(of: selectionEpoch) { _, _ in
            selectedSource = preview.source
            selectedUnit = preview.selectedWeightUnit
        }
    }

    private func previewErrorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(FitlogPalette.caution)
                .accessibilityHidden(true)
            Text(message)
                .font(.caption)
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.caution.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(FitlogPalette.caution.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(presentation.sourceName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityAddTraits(.isHeader)
            Text("Review the detected source, exercise mapping, and skipped duplicates before merging history into \(AppBrand.name).")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Source app")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Picker("Source app", selection: $selectedSource) {
                ForEach(presentation.candidateSources, id: \.self) { source in
                    Text(DataImportPresentation.sourceDisplayName(source)).tag(source)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Source app")
            .accessibilityHint("Chooses which CSV format to parse")
            .onChange(of: selectedSource) { _, newValue in
                guard newValue != preview.source else { return }
                onChangeSource(newValue)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
    }

    private var unitPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Weights in the file")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text("This JEFIT export does not name a unit. Confirm pounds or kilograms before importing.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Weight unit", selection: $selectedUnit) {
                Text("Pounds (lb)").tag(WeightDisplayUnit.pounds)
                Text("Kilograms (kg)").tag(WeightDisplayUnit.kilograms)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Weight unit")
            .accessibilityHint("Converts JEFIT loads into stored pounds")
            .onChange(of: selectedUnit) { _, newValue in
                guard newValue != preview.selectedWeightUnit else { return }
                onChangeWeightUnit(newValue)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            summaryRow(title: "Detected source", value: presentation.sourceName, systemImage: "square.and.arrow.down")
            summaryRow(title: "Workouts", value: presentation.workoutsToImportLabel, systemImage: "figure.strengthtraining.traditional")
            summaryRow(title: "Sets", value: presentation.totalSetsLabel, systemImage: "list.number")
            summaryRow(title: "Matched exercises", value: presentation.matchedLabel, systemImage: "link")
            summaryRow(title: "New exercises", value: presentation.newExercisesLabel, systemImage: "plus.circle")
            if let dateRangeText = presentation.dateRangeText {
                summaryRow(title: "Date range", value: dateRangeText, systemImage: "calendar")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
        .accessibilityElement(children: .contain)
    }

    private var mappingSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            mappingGroup(title: "Matched", rows: presentation.matchedMappingRows)
            mappingGroup(title: "Suggested", rows: presentation.suggestedMappingRows)
            mappingGroup(title: "Unmatched", rows: presentation.unmatchedMappingRows)
        }
    }

    @ViewBuilder
    private func mappingGroup(title: String, rows: [CSVExerciseMappingRow]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(rows) { row in
                    mappingRow(row)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .carbideCardChrome()
        }
    }

    private func mappingRow(_ row: CSVExerciseMappingRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.importedName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text(mappingCaption(for: row))
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if row.canAcceptSuggestion {
                    mappingAction("Accept") {
                        onAcceptSuggestion(row)
                    }
                    .accessibilityHint("Uses the suggested library exercise for this import")
                }
                mappingAction("Remap") {
                    remapTarget = row
                }
                .accessibilityHint("Opens a searchable library picker")
                mappingAction("Create custom") {
                    customTarget = row
                }
                .accessibilityHint("Creates a custom exercise when you confirm Import")
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(row.importedName), \(mappingCaption(for: row))")
    }

    private func mappingAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }

    private func mappingCaption(for row: CSVExerciseMappingRow) -> String {
        if row.isRemembered {
            return "Remembered as \(row.resolvedDisplayName)"
        }
        switch row.decision {
        case .link(_, let displayName):
            if row.group == .suggested, row.suggestedExerciseName == displayName {
                return "Suggested match: \(displayName)"
            }
            return "Maps to \(displayName)"
        case .createCustom(let displayName):
            if row.group == .suggested, let suggestion = row.suggestedExerciseName {
                return "Will create \(displayName). Suggested match: \(suggestion)"
            }
            return "Will create custom exercise \(displayName)"
        }
    }

    private var duplicateCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Duplicate workouts")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Text("\(presentation.duplicatesLabel). Re-importing the same file will not duplicate history.")
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(presentation.duplicatesLabel)
    }

    private var skippedCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(FitlogPalette.caution)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Skipped rows")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Text("\(presentation.skippedRowsLabel) could not be imported.")
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.caution.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(FitlogPalette.caution.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Skipped rows, \(presentation.skippedRowsLabel) could not be imported")
    }

    private var warningsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    warningsExpanded.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(FitlogPalette.caution)
                        .accessibilityHidden(true)
                    Text(presentation.warningsLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer()
                    Image(systemName: warningsExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(presentation.warningsLabel)
            .accessibilityHint(warningsExpanded ? "Collapses row warnings" : "Expands row warnings")
            .accessibilityAddTraits(.isButton)

            if warningsExpanded {
                ForEach(presentation.warnings) { warning in
                    VStack(alignment: .leading, spacing: 2) {
                        if let row = warning.rowNumber {
                            Text("Row \(row)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.secondaryText)
                        }
                        Text(warning.message)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.caution.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(FitlogPalette.caution.opacity(0.35), lineWidth: 1)
        )
    }

    private func summaryRow(title: String, value: String, systemImage: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(FitlogPalette.accent)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private var importButton: some View {
        Button(action: commit) {
            Text(DataImportPresentation.previewImportAction)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(FitlogPalette.obsidian)
                .background(
                    presentation.canImport ? FitlogPalette.ice : FitlogPalette.ice.opacity(0.4),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .disabled(!presentation.canImport)
        .accessibilityLabel("Import")
        .accessibilityHint("Merges the previewed workouts into history")
        .accessibilityAddTraits(.isButton)
        .sensoryFeedback(.success, trigger: didImport)
    }

    private func commit() {
        didImport = true
        onImport()
        dismiss()
    }

    private func cancel() {
        onCancel()
        dismiss()
    }
}

#Preview("Fitbod preview") {
    CompetitorCSVImportPreviewSheet(
        preview: CompetitorCSVImportPreview(
            source: .fitbod,
            detection: CSVSourceDetection(source: .fitbod, candidates: [.fitbod], needsWeightUnitChoice: false),
            summary: ThirdPartyCSVImportSummary(
                source: .fitbod,
                sessions: [],
                linked: 4,
                custom: 1,
                skippedRows: 0,
                unmatchedExerciseNames: ["Zercher Carry Special"],
                dateRange: Date(timeIntervalSince1970: 1_766_000_000)...Date(timeIntervalSince1970: 1_767_000_000)
            ),
            totalSets: 18,
            workoutsToImport: 3,
            duplicateWorkoutsSkipped: 0,
            warnings: [],
            needsWeightUnitChoice: false,
            selectedWeightUnit: .pounds
        ),
        onImport: {}
    )
}

#Preview("JEFIT preview dark") {
    CompetitorCSVImportPreviewSheet(
        preview: CompetitorCSVImportPreview(
            source: .jefit,
            detection: CSVSourceDetection(source: .jefit, candidates: [.jefit], needsWeightUnitChoice: true),
            summary: ThirdPartyCSVImportSummary(
                source: .jefit,
                sessions: [],
                linked: 2,
                custom: 0,
                skippedRows: 2,
                unmatchedExerciseNames: [],
                dateRange: Date(timeIntervalSince1970: 1_766_000_000)...Date(timeIntervalSince1970: 1_766_000_000)
            ),
            totalSets: 9,
            workoutsToImport: 1,
            duplicateWorkoutsSkipped: 1,
            warnings: [CSVImportWarning(rowNumber: 4, message: "Malformed set token \"heavy\".")],
            needsWeightUnitChoice: true,
            selectedWeightUnit: .kilograms
        ),
        onImport: {}
    )
    .preferredColorScheme(.dark)
}

#Preview("Boostcamp preview") {
    CompetitorCSVImportPreviewSheet(
        preview: CompetitorCSVImportPreview(
            source: .boostcamp,
            detection: CSVSourceDetection(
                source: .boostcamp,
                candidates: [.boostcamp, .strong],
                needsWeightUnitChoice: false
            ),
            summary: ThirdPartyCSVImportSummary(
                source: .boostcamp,
                sessions: [],
                linked: 6,
                custom: 2,
                skippedRows: 1,
                unmatchedExerciseNames: [],
                dateRange: nil
            ),
            totalSets: 24,
            workoutsToImport: 4,
            duplicateWorkoutsSkipped: 0,
            warnings: [],
            needsWeightUnitChoice: false,
            selectedWeightUnit: .pounds
        ),
        onImport: {}
    )
    .preferredColorScheme(.light)
}
