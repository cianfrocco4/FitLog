//
//  ThirdPartyCSVImportSummarySheet.swift
//  FitLog
//
//  Concise Hevy / Strong merge results after a non-destructive CSV import.
//

import SwiftUI

struct ThirdPartyCSVImportSummarySheet: View {
    let summary: ThirdPartyCSVImportSummary
    var undoSnapshot: LocalDataSnapshotMetadata? = nil
    var onUndoLastImport: (() -> Void)? = nil
    var onDismiss: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var showUndoConfirm = false
    @State private var undoErrorMessage: String?

    private var presentation: ThirdPartyCSVImportSummaryPresentation {
        ThirdPartyCSVImportSummaryPresentation(summary: summary)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                header
                statsCard
                if presentation.showsSkippedRows {
                    skippedCard
                }
                Spacer(minLength: 0)
                if undoSnapshot != nil, onUndoLastImport != nil {
                    undoButton
                }
                doneButton
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(FitlogPalette.canvas)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { close() }
                        .accessibilityHint("Closes the import summary")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .confirmationDialog(
            LocalDataSnapshotPresentation.undoConfirmTitle(),
            isPresented: $showUndoConfirm,
            titleVisibility: .visible
        ) {
            Button(LocalDataSnapshotPresentation.undoLastImportTitle, role: .destructive) {
                onUndoLastImport?()
                close()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(undoSnapshot.map { LocalDataSnapshotPresentation.undoConfirmMessage(metadata: $0) } ?? "")
        }
        .alert(
            LocalDataSnapshotPresentation.undoLastImportTitle,
            isPresented: Binding(
                get: { undoErrorMessage != nil },
                set: { if !$0 { undoErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(undoErrorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(presentation.sourceName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityAddTraits(.isHeader)
            Text("Workout history was merged into \(AppBrand.name). Existing workouts, programs, and settings were left in place.")
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            summaryRow(
                title: "Sessions",
                value: presentation.sessionCountLabel,
                systemImage: "figure.strengthtraining.traditional"
            )
            summaryRow(
                title: "Linked exercises",
                value: presentation.linkedLabel,
                systemImage: "link"
            )
            summaryRow(
                title: "Custom exercises",
                value: presentation.customLabel,
                systemImage: "plus.circle"
            )
            if let dateRangeText = presentation.dateRangeText {
                summaryRow(
                    title: "Date range",
                    value: dateRangeText,
                    systemImage: "calendar"
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
        .accessibilityElement(children: .contain)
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

    private var undoButton: some View {
        Button {
            showUndoConfirm = true
        } label: {
            Text(LocalDataSnapshotPresentation.undoLastImportTitle)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(FitlogPalette.primaryText)
                .background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LocalDataSnapshotPresentation.undoLastImportTitle)
        .accessibilityHint(LocalDataSnapshotPresentation.undoLastImportHint)
        .accessibilityAddTraits(.isButton)
    }

    private var doneButton: some View {
        Button(action: close) {
            Text("Done")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(FitlogPalette.obsidian)
                .background(FitlogPalette.ice, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Done")
        .accessibilityHint("Closes the import summary")
        .accessibilityAddTraits(.isButton)
    }

    private func close() {
        onDismiss()
        dismiss()
    }
}

#Preview("Hevy summary") {
    ThirdPartyCSVImportSummarySheet(
        summary: ThirdPartyCSVImportSummary(
            source: .hevy,
            sessions: [],
            linked: 4,
            custom: 1,
            skippedRows: 0,
            unmatchedExerciseNames: ["Zercher Carry Special"],
            dateRange: Date(timeIntervalSince1970: 1_766_000_000)...Date(timeIntervalSince1970: 1_767_000_000)
        )
    )
}

#Preview("Strong summary with skipped rows") {
    ThirdPartyCSVImportSummarySheet(
        summary: ThirdPartyCSVImportSummary(
            source: .strong,
            sessions: [],
            linked: 2,
            custom: 0,
            skippedRows: 3,
            unmatchedExerciseNames: [],
            dateRange: Date(timeIntervalSince1970: 1_766_000_000)...Date(timeIntervalSince1970: 1_766_000_000)
        )
    )
    .preferredColorScheme(.light)
}

#Preview("Hevy summary dark") {
    ThirdPartyCSVImportSummarySheet(
        summary: ThirdPartyCSVImportSummary(
            source: .hevy,
            sessions: [],
            linked: 6,
            custom: 2,
            skippedRows: 1,
            unmatchedExerciseNames: [],
            dateRange: nil
        )
    )
    .preferredColorScheme(.dark)
}
