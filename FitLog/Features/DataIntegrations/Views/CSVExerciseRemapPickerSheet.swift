//
//  CSVExerciseRemapPickerSheet.swift
//  FitLog
//
//  Searchable library picker for remapping an imported CSV exercise.
//  1-tap search auto-focus, high-contrast toolbar, native half-sheet.
//

import SwiftUI

struct CSVExerciseRemapPickerSheet: View {
    let importedName: String
    let library: [Exercise]
    var onSelect: (Exercise) -> Void
    var onCancel: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = HomeWorkoutSearchPresentation.collapsed
    @FocusState private var isSearchFieldFocused: Bool

    private var filtered: [Exercise] {
        let query = search.trimmedQuery
        return library
            .filter { $0.matchesExerciseSearch(query: query, resolvedDisplayName: $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                searchHeader
                if filtered.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(filtered) { exercise in
                            Button {
                                onSelect(exercise)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(.body)
                                        .foregroundStyle(FitlogPalette.primaryText)
                                    if !exercise.targetedMuscles.isEmpty {
                                        Text(exercise.targetedMuscles.map(\.rawValue.capitalized).joined(separator: ", "))
                                            .font(.caption)
                                            .foregroundStyle(FitlogPalette.secondaryText)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(exercise.name)
                            .accessibilityHint("Maps \(importedName) to this library exercise")
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .listStyle(.plain)
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Remap exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }
                        .carbideToolbarTextButton()
                        .accessibilityHint("Closes the exercise picker without changing the mapping")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var searchHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(importedName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button {
                    toggleSearch()
                } label: {
                    Image(systemName: search.isExpanded ? "xmark.circle.fill" : "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(search.isExpanded ? "Close exercise search" : "Search exercises")
                .accessibilityHint(
                    search.isExpanded
                        ? "Clears the query and dismisses search"
                        : "Opens search and focuses the field"
                )
            }
            if search.isExpanded {
                TextField("Search exercises", text: $search.query)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isSearchFieldFocused)
                    .submitLabel(.search)
                    .accessibilityLabel("Search exercises")
                    .accessibilityHint("Filters the library by name or muscle")
                    .task {
                        await focusSearchFieldIfNeeded()
                    }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        Text(search.trimmedQuery.isEmpty ? "No library exercises available." : "No exercises match that search.")
            .font(.subheadline)
            .foregroundStyle(FitlogPalette.secondaryText)
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func toggleSearch() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            search.tapSearchControl()
        }
        if !search.isExpanded {
            isSearchFieldFocused = false
        }
    }

    private func focusSearchFieldIfNeeded() async {
        guard search.consumePendingAutoFocus() else { return }
        await Task.yield()
        guard search.isExpanded else { return }
        isSearchFieldFocused = true
    }

    private func cancel() {
        onCancel()
        dismiss()
    }
}

#Preview("Remap picker") {
    CSVExerciseRemapPickerSheet(
        importedName: "Bench Press (Barbell)",
        library: [
            Exercise(
                id: UUID(),
                name: "Barbell Bench Press",
                description: "",
                targetedMuscles: [.chest]
            )
        ],
        onSelect: { _ in }
    )
}
