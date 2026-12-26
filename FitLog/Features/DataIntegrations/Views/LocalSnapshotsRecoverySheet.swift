//
//  LocalSnapshotsRecoverySheet.swift
//  FitLog
//
//  On-device snapshot list with create, restore, and delete. Restore always
//  asks for confirmation and writes a safety snapshot first.
//

import SwiftUI

struct LocalSnapshotsRecoverySheet: View {
    let service: LocalDataSnapshotService
    var onChange: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var snapshots: [LocalDataSnapshotMetadata] = []
    @State private var pendingRestore: LocalDataSnapshotMetadata?
    @State private var pendingDelete: LocalDataSnapshotMetadata?
    @State private var alertMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            Group {
                if snapshots.isEmpty {
                    emptyState
                } else {
                    snapshotList
                }
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(LocalDataSnapshotPresentation.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityHint("Closes local snapshots")
                        .carbideToolbarTextButton()
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(LocalDataSnapshotPresentation.createSnapshotTitle) {
                        createSnapshot()
                    }
                    .disabled(isWorking)
                    .accessibilityLabel(LocalDataSnapshotPresentation.createSnapshotTitle)
                    .accessibilityHint(LocalDataSnapshotPresentation.createSnapshotHint)
                    .accessibilityAddTraits(.isButton)
                        .carbideToolbarTextButton()
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text(LocalDataSnapshotPresentation.offlineFooter)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(FitlogPalette.canvas)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: reload)
        .confirmationDialog(
            LocalDataSnapshotPresentation.restoreConfirmTitle,
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(LocalDataSnapshotPresentation.restoreConfirmAction, role: .destructive) {
                if let pendingRestore {
                    restore(pendingRestore)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingRestore = nil
            }
        } message: {
            Text(pendingRestore.map { LocalDataSnapshotPresentation.restoreConfirmMessage(metadata: $0) } ?? "")
        }
        .confirmationDialog(
            LocalDataSnapshotPresentation.deleteConfirmTitle,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(LocalDataSnapshotPresentation.deleteConfirmAction, role: .destructive) {
                if let pendingDelete {
                    delete(pendingDelete)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            Text(pendingDelete.map { LocalDataSnapshotPresentation.deleteConfirmMessage(metadata: $0) } ?? "")
        }
        .alert(
            LocalDataSnapshotPresentation.sheetTitle,
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .sensoryFeedback(.success, trigger: snapshots.count)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.largeTitle)
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityHidden(true)
            Text(LocalDataSnapshotPresentation.emptyTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text(LocalDataSnapshotPresentation.emptyMessage)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(LocalDataSnapshotPresentation.createSnapshotTitle) {
                createSnapshot()
            }
            .buttonStyle(.carbideProminent)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .disabled(isWorking)
            .accessibilityLabel(LocalDataSnapshotPresentation.createSnapshotTitle)
            .accessibilityHint(LocalDataSnapshotPresentation.createSnapshotHint)
            .accessibilityAddTraits(.isButton)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var snapshotList: some View {
        List {
            ForEach(snapshots) { metadata in
                snapshotRow(metadata)
                    .listRowBackground(FitlogPalette.card)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = metadata
                        } label: {
                            Label(LocalDataSnapshotPresentation.deleteTitle, systemImage: "trash")
                        }
                        .accessibilityLabel(LocalDataSnapshotPresentation.deleteTitle)
                        .accessibilityHint("Deletes this snapshot from the device")
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func snapshotRow(_ metadata: LocalDataSnapshotMetadata) -> some View {
        let row = LocalDataSnapshotRowPresentation(metadata: metadata)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.reasonBadge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(FitlogPalette.accent.opacity(0.12), in: Capsule())
                Spacer(minLength: 8)
                Text(row.timestampText)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            HStack(spacing: 12) {
                Label(row.workoutCountLabel, systemImage: "figure.strengthtraining.traditional")
                Label(row.exerciseCountLabel, systemImage: "dumbbell")
                Label(row.fileSizeLabel, systemImage: "internaldrive")
            }
            .font(.caption)
            .foregroundStyle(FitlogPalette.secondaryText)
            .labelStyle(.titleAndIcon)
            HStack {
                Button(LocalDataSnapshotPresentation.restoreTitle) {
                    pendingRestore = metadata
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
                .accessibilityLabel("Restore snapshot from \(row.timestampText)")
                .accessibilityHint("Asks for confirmation, then replaces current data after saving a safety snapshot")
                .accessibilityAddTraits(.isButton)
                Spacer()
                Button(LocalDataSnapshotPresentation.deleteTitle, role: .destructive) {
                    pendingDelete = metadata
                }
                .disabled(isWorking)
                .accessibilityLabel("Delete snapshot from \(row.timestampText)")
                .accessibilityHint("Asks for confirmation before removing this snapshot")
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(row.accessibilityLabel)
    }

    private func reload() {
        snapshots = service.listSnapshots()
        onChange()
    }

    private func createSnapshot() {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try service.createManualSnapshot()
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func restore(_ metadata: LocalDataSnapshotMetadata) {
        pendingRestore = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try service.restoreSnapshot(id: metadata.id)
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func delete(_ metadata: LocalDataSnapshotMetadata) {
        pendingDelete = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try service.deleteSnapshot(id: metadata.id)
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

#Preview("Empty snapshots") {
    LocalSnapshotsRecoverySheet(service: LocalDataSnapshotService(store: LocalDataSnapshotStore(
        directoryURL: FileManager.default.temporaryDirectory.appending(path: "PreviewEmptySnapshots", directoryHint: .isDirectory)
    )))
}

#Preview("Empty snapshots dark") {
    LocalSnapshotsRecoverySheet(service: LocalDataSnapshotService(store: LocalDataSnapshotStore(
        directoryURL: FileManager.default.temporaryDirectory.appending(path: "PreviewEmptySnapshotsDark", directoryHint: .isDirectory)
    )))
    .preferredColorScheme(.dark)
}
