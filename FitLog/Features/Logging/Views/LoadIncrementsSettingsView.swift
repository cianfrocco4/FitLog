//
//  LoadIncrementsSettingsView.swift
//  FitLog
//
//  Robinhood-style editor for per-equipment and per-exercise load increments.
//

import SwiftUI

struct LoadIncrementsSettingsView: View {
    let unit: WeightDisplayUnit
    let exercises: [LoadIncrementExerciseChoice]

    @State private var configuration = LoadIncrementConfiguration.default
    @State private var editor: LoadIncrementEditorTarget?
    @State private var showResetConfirmation = false
    @State private var showExercisePicker = false
    @State private var pendingExerciseChoice: LoadIncrementExerciseChoice?

    private let store = UserDefaultsLoadIncrementStore()

    var body: some View {
        List {
            Section {
                ForEach(equipmentRows) { row in
                    Button {
                        editor = .equipment(row.profile)
                    } label: {
                        LoadIncrementHairlineRow(
                            title: row.title,
                            subtitle: LoadIncrementSettingsPresentation.equipmentSubtitle(for: row.profile),
                            value: row.incrementLabel,
                            footnote: row.isCustom ? "Custom" : "Default"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(row.title), \(row.incrementLabel)")
                    .accessibilityHint("Edits the \(unit.shortLabel) increment for \(row.title)")
                    .accessibilityAddTraits(.isButton)
                }
            } header: {
                Text("Equipment")
            } footer: {
                Text("Used when an exercise has no custom increment. Showing \(unit.shortLabel) steps.")
                    .font(.caption2)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }

            Section {
                if exerciseRows.isEmpty {
                    Text("No exercise overrides")
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityLabel("No exercise overrides")
                } else {
                    ForEach(exerciseRows) { row in
                        Button {
                            editor = .exercise(row.exerciseId, row.name)
                        } label: {
                            LoadIncrementHairlineRow(
                                title: row.name,
                                subtitle: row.hasCurrentUnitOverride ? "Custom increment" : "Saved in the other unit",
                                value: row.incrementLabel,
                                footnote: nil
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(row.name), \(row.incrementLabel)")
                        .accessibilityHint("Edits or removes this exercise override")
                        .accessibilityAddTraits(.isButton)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Remove", role: .destructive) {
                                removeExerciseOverride(row.exerciseId)
                            }
                            .accessibilityLabel("Remove override for \(row.name)")
                        }
                    }
                }

                Button {
                    showExercisePicker = true
                } label: {
                    LoadIncrementHairlineRow(
                        title: "Add exercise override",
                        subtitle: nil,
                        value: nil,
                        footnote: nil,
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add exercise override")
                .accessibilityHint("Chooses an exercise and sets a custom increment")
                .accessibilityAddTraits(.isButton)
            } header: {
                Text("Exercises")
            }

            Section {
                Button(role: .destructive) {
                    showResetConfirmation = true
                } label: {
                    Text(LoadIncrementSettingsPresentation.resetTitle)
                        .font(.body)
                        .foregroundStyle(FitlogPalette.destructive)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                }
                .disabled(!LoadIncrementSettingsPresentation.hasAnyOverride(configuration))
                .accessibilityLabel(LoadIncrementSettingsPresentation.resetTitle)
                .accessibilityHint("Clears custom increments after confirmation")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(FitlogPalette.canvas)
        .navigationTitle(LoadIncrementSettingsPresentation.screenTitle)
        .navigationBarTitleDisplayMode(.large)
        .onAppear(perform: reload)
        .sheet(item: $editor) { target in
            LoadIncrementEditorSheet(
                target: target,
                unit: unit,
                initialText: initialEditorText(for: target),
                defaultHint: defaultHint(for: target),
                onSave: { value in
                    save(target: target, value: value)
                },
                onClear: {
                    clear(target: target)
                }
            )
        }
        .sheet(isPresented: $showExercisePicker, onDismiss: {
            if let choice = pendingExerciseChoice {
                pendingExerciseChoice = nil
                editor = .exercise(choice.id, choice.name)
            }
        }) {
            LoadIncrementExercisePickerSheet(
                unit: unit,
                exercises: exercises,
                configuration: configuration,
                onPick: { choice in
                    pendingExerciseChoice = choice
                    showExercisePicker = false
                }
            )
        }
        .confirmationDialog(
            LoadIncrementSettingsPresentation.resetConfirmTitle,
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button(LoadIncrementSettingsPresentation.resetTitle, role: .destructive) {
                store.resetAll()
                reload()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(LoadIncrementSettingsPresentation.resetConfirmMessage)
        }
    }

    private var equipmentRows: [LoadIncrementEquipmentRowModel] {
        LoadIncrementSettingsPresentation.equipmentRows(unit: unit, configuration: configuration)
    }

    private var exerciseRows: [LoadIncrementExerciseOverrideRowModel] {
        LoadIncrementSettingsPresentation.exerciseOverrideRows(
            unit: unit,
            configuration: configuration,
            exercises: exercises
        )
    }

    private func reload() {
        configuration = store.currentConfiguration()
    }

    private func initialEditorText(for target: LoadIncrementEditorTarget) -> String {
        switch target {
        case .equipment(let profile):
            let displayed = LoadIncrementSettingsPresentation.displayedEquipmentIncrement(
                profile: profile,
                unit: unit,
                configuration: configuration
            )
            return WeightStoreConversion.formatPlateDisplay(displayed.value)
        case .exercise(let id, _):
            if let value = LoadIncrementValidation.sanitizedIncrement(
                configuration.exerciseOverride(for: id, unit: unit)
            ) {
                return WeightStoreConversion.formatPlateDisplay(value)
            }
            return ""
        }
    }

    private func defaultHint(for target: LoadIncrementEditorTarget) -> String {
        switch target {
        case .equipment(let profile):
            let fallback = EquipmentLoadIncrementResolver.defaultIncrement(for: profile, unit: unit)
            return "Default \(LoadIncrementSettingsPresentation.formatIncrement(fallback, unit: unit))"
        case .exercise:
            return "Overrides equipment and default increments for this lift."
        }
    }

    private func save(target: LoadIncrementEditorTarget, value: Double) {
        do {
            switch target {
            case .equipment(let profile):
                try store.setEquipmentOverride(value, for: profile, unit: unit)
            case .exercise(let id, _):
                try store.setExerciseOverride(value, for: id, unit: unit)
            }
            reload()
        } catch {
            reload()
        }
    }

    private func clear(target: LoadIncrementEditorTarget) {
        do {
            switch target {
            case .equipment(let profile):
                try store.removeEquipmentOverride(for: profile, unit: unit)
            case .exercise(let id, _):
                try store.removeExerciseOverride(for: id, unit: unit)
            }
            reload()
        } catch {
            reload()
        }
    }

    private func removeExerciseOverride(_ exerciseId: UUID) {
        try? removeExerciseOverrideFromStore(exerciseId)
        reload()
    }

    /// Exercise rows represent the lift, not one display unit, so removal clears both `lb` and `kg`.
    private func removeExerciseOverrideFromStore(_ exerciseId: UUID) throws {
        try store.removeExerciseOverride(for: exerciseId, unit: .pounds)
        try store.removeExerciseOverride(for: exerciseId, unit: .kilograms)
    }
}

private enum LoadIncrementEditorTarget: Identifiable, Equatable {
    case equipment(LoadEquipmentProfile)
    case exercise(UUID, String)

    var id: String {
        switch self {
        case .equipment(let profile): return "equipment.\(profile.rawValue)"
        case .exercise(let id, _): return "exercise.\(id.uuidString)"
        }
    }

    var title: String {
        switch self {
        case .equipment(let profile):
            return LoadIncrementSettingsPresentation.equipmentTitle(for: profile)
        case .exercise(_, let name):
            return name
        }
    }
}

private struct LoadIncrementHairlineRow: View {
    let title: String
    var subtitle: String?
    var value: String?
    var footnote: String?
    var showsChevron: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(FitlogPalette.primaryText)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                if let footnote, !footnote.isEmpty {
                    Text(footnote)
                        .font(.caption2)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct LoadIncrementEditorSheet: View {
    let target: LoadIncrementEditorTarget
    let unit: WeightDisplayUnit
    let initialText: String
    let defaultHint: String
    let onSave: (Double) -> Void
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var showInvalid = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Increment", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(FitlogPalette.primaryText)
                            .accessibilityLabel("Increment in \(unit.shortLabel)")
                        Text(unit.shortLabel)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .padding(.vertical, 6)
                } footer: {
                    Text(showInvalid ? LoadIncrementSettingsPresentation.invalidIncrementMessage : defaultHint)
                        .font(.caption)
                        .foregroundStyle(showInvalid ? FitlogPalette.destructive : FitlogPalette.secondaryText)
                }

                Section {
                    Button("Use default") {
                        onClear()
                        dismiss()
                    }
                    .foregroundStyle(FitlogPalette.accent)
                    .accessibilityLabel("Use default increment")
                    .accessibilityHint("Removes the custom \(unit.shortLabel) increment for this row")
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .carbideToolbarTextButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .accessibilityLabel("Save increment")
                        .carbideToolbarTextButton()
                }
            }
            .onAppear { text = initialText }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let value = LoadIncrementSettingsPresentation.parseIncrement(text) else {
            showInvalid = true
            return
        }
        onSave(value)
        dismiss()
    }
}

private struct LoadIncrementExercisePickerSheet: View {
    let unit: WeightDisplayUnit
    let exercises: [LoadIncrementExerciseChoice]
    let configuration: LoadIncrementConfiguration
    let onPick: (LoadIncrementExerciseChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { exercise in
                    Button {
                        onPick(exercise)
                    } label: {
                        HStack {
                            Text(exercise.name)
                                .foregroundStyle(FitlogPalette.primaryText)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(exercise.name)
                    .accessibilityHint("Sets a custom \(unit.shortLabel) increment")
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .navigationTitle("Choose exercise")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search exercises")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
        }
    }

    private var filtered: [LoadIncrementExerciseChoice] {
        LoadIncrementSettingsPresentation.addableExercises(
            exercises: exercises,
            configuration: configuration,
            unit: unit,
            query: query
        )
    }
}

#Preview("Load increments") {
    NavigationStack {
        LoadIncrementsSettingsView(
            unit: .pounds,
            exercises: [
                LoadIncrementExerciseChoice(id: UUID(), name: "Barbell Bench Press")
            ]
        )
    }
}
