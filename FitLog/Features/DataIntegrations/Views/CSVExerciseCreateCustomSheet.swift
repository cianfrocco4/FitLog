//
//  CSVExerciseCreateCustomSheet.swift
//  FitLog
//
//  Names a custom exercise for a CSV import mapping. Nothing is saved until Import.
//

import SwiftUI

struct CSVExerciseCreateCustomSheet: View {
    let importedName: String
    var onCreate: (String) -> Void
    var onCancel: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @FocusState private var isNameFocused: Bool

    init(
        importedName: String,
        onCreate: @escaping (String) -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.importedName = importedName
        self.onCreate = onCreate
        self.onCancel = onCancel
        _name = State(initialValue: importedName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("This name is used only after you confirm Import.")
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("Exercise name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .accessibilityLabel("Custom exercise name")
                    .accessibilityHint("Names the custom exercise created when you import")
                Spacer()
            }
            .padding(20)
            .background(FitlogPalette.canvas)
            .navigationTitle("Create custom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }
                        .carbideToolbarTextButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use name") { commit() }
                        .disabled(trimmedName.isEmpty)
                        .carbideToolbarTextButton()
                        .accessibilityHint("Keeps this custom name for the pending import")
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear {
            isNameFocused = true
        }
    }

    private func commit() {
        guard !trimmedName.isEmpty else { return }
        onCreate(trimmedName)
        dismiss()
    }

    private func cancel() {
        onCancel()
        dismiss()
    }
}

#Preview("Create custom") {
    CSVExerciseCreateCustomSheet(importedName: "Zercher Carry Special", onCreate: { _ in })
}
