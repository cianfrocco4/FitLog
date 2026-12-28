//
//  RoutineSharingPreviewSheet.swift
//  FitLog
//
//  Pre-commit preview for a shared routine or program. Nothing is saved until Import.
//

import SwiftUI

struct RoutineSharingPreviewSheet: View {
    let preview: RoutineSharingPreview
    var library: [Exercise] = []
    var errorMessage: String? = nil
    var collisionConfirmed: Bool = false
    var programImportMode: RoutineSharingProgramImportMode? = nil
    var onAcceptSuggestion: (CSVExerciseMappingRow) -> Void = { _ in }
    var onRemap: (CSVExerciseMappingRow, Exercise) -> Void = { _, _ in }
    var onCreateCustom: (CSVExerciseMappingRow, String) -> Void = { _, _ in }
    var onConfirmCollision: () -> Void = {}
    var onChooseProgramImportMode: (RoutineSharingProgramImportMode) -> Void = { _ in }
    var onImport: () -> Void
    var onCancel: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var remapTarget: CSVExerciseMappingRow?
    @State private var customTarget: CSVExerciseMappingRow?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.sectionGap) {
                    header
                    if let errorMessage, !errorMessage.isEmpty {
                        messageCard(errorMessage, tint: FitlogPalette.destructive)
                    }
                    structureCard
                    if !preview.limitationFlags.isEmpty {
                        limitationCard
                    }
                    mappingSection
                    if preview.requiresActiveProgramChoice {
                        activeProgramCard
                    }
                    if preview.requiresNameCollisionConfirmation {
                        collisionCard
                    }
                    importButton
                }
                .padding(CarbideSpacing.screenHorizontalMargin)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Import preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }
                        .carbideToolbarTextButton()
                        .accessibilityHint("Closes the preview without importing")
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
        .accessibilityIdentifier(FitLogA11yID.routineSharingPreview)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(preview.document.kind == .program ? "Training program" : "Routine")
                .carbideCaption()
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityAddTraits(.isHeader)
            Text(preview.document.name)
                .carbideSectionHeader()
                .foregroundStyle(FitlogPalette.primaryText)
            Text("Review structure, exercise mapping, and limitations before anything is saved.")
                .carbideBody()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var structureCard: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            ForEach(preview.document.weeks, id: \.weekIndex) { week in
                VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
                    Text(week.name ?? "Week \(week.weekIndex)")
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.primaryText)
                    ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                        dayBlock(day)
                    }
                }
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
    }

    private func dayBlock(_ day: RoutineSharingDay) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(day.name)
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
            ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, exercise in
                HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
                    VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                        Text(exercise.name)
                            .carbideBody()
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(targetLine(exercise))
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    Spacer(minLength: CarbideSpacing.xs)
                    if let group = exercise.supersetGroup {
                        Text("Superset \(group)")
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.primaryText)
                            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                            .background(FitlogPalette.accent.opacity(0.16), in: Capsule())
                            .accessibilityLabel("Superset \(group)")
                    }
                }
            }
        }
        .padding(.top, CarbideSpacing.xs)
    }

    private var limitationCard: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Training limitations")
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            ForEach(preview.limitationFlags) { flag in
                Text("\(flag.exerciseName): \(flag.summary)")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FitlogPalette.caution.opacity(0.12),
            in: RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .strokeBorder(FitlogPalette.caution.opacity(0.35), lineWidth: 1)
        )
    }

    private var mappingSection: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.md) {
            mappingGroup(title: "Matched", rows: preview.matchedMappingRows)
            mappingGroup(title: "Suggested", rows: preview.suggestedMappingRows)
            mappingGroup(title: "Unmatched", rows: preview.unmatchedMappingRows)
        }
    }

    @ViewBuilder
    private func mappingGroup(title: String, rows: [CSVExerciseMappingRow]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
                Text(title)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(rows) { row in
                    mappingRow(row)
                }
            }
            .padding(CarbideSpacing.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .carbideCardChrome()
        }
    }

    private func mappingRow(_ row: CSVExerciseMappingRow) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(row.importedName)
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
            Text(mappingCaption(for: row))
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
            HStack(spacing: CarbideSpacing.sm) {
                if row.canAcceptSuggestion {
                    Button("Accept") { onAcceptSuggestion(row) }
                        .carbideTapTarget()
                        .accessibilityHint("Uses the suggested library exercise")
                }
                Button("Remap") { remapTarget = row }
                    .carbideTapTarget()
                    .accessibilityHint("Picks a different library exercise")
                Button("Custom") { customTarget = row }
                    .carbideTapTarget()
                    .accessibilityHint("Creates a custom exercise after import")
            }
            .foregroundStyle(FitlogPalette.accent)
        }
    }

    private var activeProgramCard: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text("Program already active")
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
            Text(activeProgramMessage)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Replace active program") {
                onChooseProgramImportMode(.replaceActiveProgram)
            }
            .buttonStyle(.bordered)
            .carbideTapTarget()
            .accessibilityHint("Saves the imported workouts and replaces the active program")
            Button("Import workouts only") {
                onChooseProgramImportMode(.importWorkoutsOnly)
            }
            .buttonStyle(.bordered)
            .carbideTapTarget()
            .accessibilityHint("Adds the imported workouts and keeps the current active program")
            if let programImportMode {
                Text(programImportModeCaption(programImportMode))
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
    }

    private var collisionCard: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text("Name already in use")
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
            Text(collisionMessage)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if collisionConfirmed {
                Text("Import will add new workouts. Existing routines stay unchanged.")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
            } else {
                Button("Create as new") { onConfirmCollision() }
                    .buttonStyle(.bordered)
                    .carbideTapTarget()
                    .accessibilityHint("Keeps existing routines and imports new workouts")
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
    }

    private var importButton: some View {
        Button(action: onImport) {
            Text("Import")
                .frame(maxWidth: .infinity)
                .carbideTapTarget()
        }
        .buttonStyle(.carbideProminent)
        .disabled(!canImport)
        .accessibilityLabel("Import")
        .accessibilityHint("Saves this routine or program after confirmation")
        .accessibilityIdentifier(FitLogA11yID.routineSharingConfirm)
    }

    private var canImport: Bool {
        errorMessage == nil
            && (!preview.requiresNameCollisionConfirmation || collisionConfirmed)
            && (!preview.requiresActiveProgramChoice || programImportMode != nil)
    }

    private var activeProgramMessage: String {
        let name = preview.activeProgramName ?? "the current program"
        return "“\(name)” is already the active program. Carbide keeps one active program, so choose whether to replace it or import the day workouts only."
    }

    private func programImportModeCaption(_ mode: RoutineSharingProgramImportMode) -> String {
        switch mode {
        case .replaceActiveProgram:
            return "Import will save the day workouts and replace the active program."
        case .importWorkoutsOnly:
            return "Import will add the day workouts and keep the current active program."
        }
    }

    private var collisionMessage: String {
        let names = preview.collidingWorkoutNames.joined(separator: ", ")
        return "“\(names)” already exists. Importing adds new workouts and never overwrites the existing routine."
    }

    private func mappingCaption(for row: CSVExerciseMappingRow) -> String {
        if row.isRemembered {
            return "Remembered mapping → \(row.resolvedDisplayName)"
        }
        switch row.decision {
        case .link(_, let displayName):
            if row.group == .suggested, !row.isAcceptedSuggestion {
                return "Suggested: \(row.suggestedExerciseName ?? displayName)"
            }
            return "Maps to \(displayName)"
        case .createCustom(let displayName):
            return "Will create \(displayName)"
        }
    }

    private func targetLine(_ exercise: RoutineSharingExercise) -> String {
        var parts = ["\(exercise.sets) × \(exercise.reps)"]
        if let weight = exercise.weight {
            let unit = (exercise.weightUnit ?? .lb).rawValue
            parts.append("\(weight.formatted()) \(unit)")
        }
        if let rest = exercise.restSeconds {
            parts.append("\(rest)s rest")
        }
        return parts.joined(separator: " · ")
    }

    private func messageCard(_ message: String, tint: Color) -> some View {
        Text(message)
            .carbideCaption()
            .foregroundStyle(FitlogPalette.primaryText)
            .padding(CarbideSpacing.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous))
    }

    private func cancel() {
        onCancel()
        dismiss()
    }
}

#Preview("Routine preview") {
    RoutineSharingPreviewSheet(
        preview: RoutineSharingPreview(
            document: RoutineSharingDocument(
                schemaVersion: 1,
                kind: .routine,
                name: "Push A",
                exportedAt: nil,
                sessionsPerWeek: 1,
                weeks: [
                    RoutineSharingWeek(
                        weekIndex: 1,
                        name: "Week 1",
                        days: [
                            RoutineSharingDay(
                                name: "Push A",
                                exercises: [
                                    RoutineSharingExercise(name: "Barbell Bench Press", sets: 3, reps: "8-12", restSeconds: 90)
                                ]
                            )
                        ]
                    )
                ]
            ),
            mappingRows: [],
            limitationFlags: [],
            collidingWorkoutNames: [],
            activeProgramName: nil
        ),
        onImport: {}
    )
}
