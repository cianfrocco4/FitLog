//
//  SplitPresetBrowser.swift
//  FitLog
//
//  Browse and select saved split presets (Task 26).
//

import SwiftUI

struct SplitPresetBrowser: View {
    @Environment(DataManager.self) var dataVM
    @Environment(\.dismiss) private var dismiss

    let onSelect: (_ name: String, _ days: [SplitBuilderEditableDay], _ sessionsPerWeek: Int, _ preferredWeekdays: [Int]) -> Void

    @State private var presets: [SDSplitPresetV2] = []
    @State private var revision = 0
    @State private var hasLoadedPresets = false
    @State private var presetToDelete: SDSplitPresetV2?
    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            if !hasLoadedPresets {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle("Saved Presets")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                                .carbideToolbarTextButton()
                        }
                    }
            } else if presets.isEmpty {
                ContentUnavailableView(
                    "No Saved Presets",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Save a split configuration from the Apply screen to reuse it later.")
                )
            } else {
                List {
                    ForEach(presets) { preset in
                        presetRow(preset)
                    }
                    .onDelete(perform: deletePresets)
                }
                .carbideOwnedEditMode()
                .navigationTitle("Saved Presets")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .carbideToolbarTextButton()
                    }
                    ToolbarItem(placement: .primaryAction) {
                        CarbideToolbarEditButton()
                    }
                }
            }
        }
        .task(id: revision) {
            presets = dataVM.loadSplitPresets()
            hasLoadedPresets = true
        }
        .confirmationDialog("Delete Preset", isPresented: $showDeleteConfirm, presenting: presetToDelete) { preset in
            Button("Delete", role: .destructive) {
                performDelete(preset)
            }
        } message: { preset in
            Text("Are you sure you want to delete '\(preset.name)'?")
        }
    }

    @ViewBuilder
    private func presetRow(_ preset: SDSplitPresetV2) -> some View {
        Button {
            selectPreset(preset)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(preset.name)
                    .font(.headline)

                HStack(spacing: 12) {
                    Label("\(preset.days.count) days", systemImage: "calendar")
                    Label("\(preset.sessionsPerWeek)/wk", systemImage: "repeat")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if !preset.notes.isEmpty {
                    Text(preset.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Text(preset.createdAt, style: .date)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
        }
        .contextMenu {
            Button(role: .destructive) {
                presetToDelete = preset
                showDeleteConfirm = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func selectPreset(_ preset: SDSplitPresetV2) {
        let domain = dataVM.splitPresetDomain(preset)
        onSelect(domain.name, domain.days, domain.sessionsPerWeek, domain.preferredWeekdays)
        dismiss()
    }

    private func deletePresets(at offsets: IndexSet) {
        let ids = offsets.compactMap { index in
            presets.indices.contains(index) ? presets[index].presetId : nil
        }
        for id in ids {
            _ = dataVM.deleteSplitPreset(id: id)
        }
        reloadPresets()
    }

    private func performDelete(_ preset: SDSplitPresetV2) {
        _ = dataVM.deleteSplitPreset(id: preset.presetId)
        reloadPresets()
    }

    private func reloadPresets() {
        presets = dataVM.loadSplitPresets()
        revision += 1
    }
}

// Preview disabled - requires ModelContainer setup
