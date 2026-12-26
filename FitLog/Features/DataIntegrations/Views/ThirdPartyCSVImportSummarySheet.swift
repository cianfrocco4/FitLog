//
//  ThirdPartyCSVImportSummarySheet.swift
//  FitLog
//
//  Session-Win-style celebration after a successful competitor CSV import.
//  Pre-import Undo stays available on this sheet.
//

import SwiftUI

struct ThirdPartyCSVImportSummarySheet: View {
    let summary: ThirdPartyCSVImportSummary
    var priorSessions: [WorkoutSession] = []
    var displayUnit: WeightDisplayUnit = .pounds
    var undoSnapshot: LocalDataSnapshotMetadata? = nil
    var onUndoLastImport: (() -> Void)? = nil
    var onDismiss: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showUndoConfirm = false
    @State private var undoErrorMessage: String?
    @State private var burstTick = 0
    @State private var successTick = 0

    private var presentation: PostImportCelebrationPresentation {
        PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: priorSessions,
            displayUnit: displayUnit
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heroBlock
                    hairlineStats
                    mergeCaption
                    if presentation.showsSkippedRows {
                        skippedRow
                    }
                    if presentation.hasPersonalRecords {
                        prSection
                    }
                    if let dateRangeText = presentation.dateRangeText {
                        detailRow(title: "Date range", value: dateRangeText)
                    }
                    detailRow(title: "Linked exercises", value: presentation.linkedLabel)
                    detailRow(title: "Custom exercises", value: presentation.customLabel)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { close() }
                        .accessibilityHint("Closes the import celebration")
                        .carbideToolbarTextButton()
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if undoSnapshot != nil, onUndoLastImport != nil {
                        undoButton
                    }
                    doneButton
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(FitlogPalette.canvas)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: successTick)
        .onAppear {
            if presentation.hasPersonalRecords {
                successTick += 1
            }
            guard !reduceMotion else { return }
            burstTick += 1
        }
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
        .accessibilityIdentifier(FitLogA11yID.importCelebrationSheet)
    }

    private var heroBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(presentation.eyebrow)
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(FitlogPalette.secondaryText)
            Text(presentation.sourceName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
            Text(presentation.heroValue)
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityHidden(true)
            Text(presentation.heroCaption)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(FitLogA11yID.importCelebrationHero)
        .accessibilityLabel(heroAccessibilityLabel)
        .accessibilityAddTraits(.isHeader)
    }

    private var hairlineStats: some View {
        HStack(spacing: 0) {
            statColumn(title: "Sessions", value: "\(presentation.sessionCount)")
            hairline
            statColumn(title: "Sets", value: "\(presentation.setCount)")
            hairline
            statColumn(title: "PRs", value: presentation.prCountLabel)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(presentation.sessionCountLabel), \(presentation.exerciseCountLabel), \(presentation.setCountLabel), \(presentation.prCallouts.count) personal records"
        )
    }

    private var mergeCaption: some View {
        Text(presentation.mergeCaption)
            .font(.subheadline)
            .foregroundStyle(FitlogPalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var skippedRow: some View {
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
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Skipped rows, \(presentation.skippedRowsLabel) could not be imported")
    }

    private var prSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PERSONAL RECORDS")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(presentation.prCallouts.enumerated()), id: \.element.id) { index, callout in
                prBadge(callout, index: index)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func prBadge(_ callout: PostImportPRCallout, index: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .foregroundStyle(FitlogPalette.caution)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text(callout.displayLine)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .scaleEffect(prScale)
        .opacity(prOpacity)
        .animation(prAnimation(index: index), value: burstTick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(callout.accessibilityLabel)
    }

    private func detailRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func statColumn(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
            Text(title)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(width: 1, height: 36)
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
        .frame(minHeight: 44)
        .accessibilityLabel(LocalDataSnapshotPresentation.undoLastImportTitle)
        .accessibilityHint(LocalDataSnapshotPresentation.undoLastImportHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(FitLogA11yID.importCelebrationUndo)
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
        .frame(minHeight: 44)
        .accessibilityLabel("Done")
        .accessibilityHint("Closes the import celebration")
        .accessibilityAddTraits(.isButton)
    }

    private var heroAccessibilityLabel: String {
        var parts = [
            "Import complete",
            presentation.sourceName,
            presentation.sessionCountLabel,
            presentation.exerciseCountLabel,
            presentation.setCountLabel
        ]
        if presentation.prCallouts.isEmpty {
            parts.append("No personal records")
        } else {
            parts.append("\(presentation.prCallouts.count) personal records")
        }
        return parts.joined(separator: ", ")
    }

    private var prScale: CGFloat {
        if reduceMotion { return 1 }
        return burstTick > 0 ? 1 : 0.86
    }

    private var prOpacity: Double {
        if reduceMotion { return 1 }
        return burstTick > 0 ? 1 : 0
    }

    private func prAnimation(index: Int) -> Animation? {
        if reduceMotion { return nil }
        return .spring(response: 0.42, dampingFraction: 0.72).delay(Double(index) * 0.06)
    }

    private func close() {
        onDismiss()
        dismiss()
    }
}

#Preview("Hevy celebration") {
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

#Preview("Strong celebration with skipped rows") {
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

#Preview("Hevy celebration dark") {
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
