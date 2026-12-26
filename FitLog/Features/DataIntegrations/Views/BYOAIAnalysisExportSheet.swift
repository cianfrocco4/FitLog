//
//  BYOAIAnalysisExportSheet.swift
//  FitLog
//
//  Focused local export sheet: format, lookback window, limitations opt-in,
//  live preview, Copy for AI, and Share. No network calls.
//

import SwiftUI
import UIKit

struct BYOAIAnalysisExportSheet: View {
    let sessions: [WorkoutSession]
    let exercises: [Exercise]
    let displayUnit: WeightDisplayUnit
    let activeLimitations: [TrainingLimitation]

    @Environment(\.dismiss) private var dismiss
    @State private var format: BYOAIAnalysisExportFormat = .markdown
    @State private var window: BYOAIAnalysisLookbackWindow = .fourWeeks
    @State private var includeActiveLimitations = false
    @State private var copiedTick = 0
    @State private var showCopied = false

    private let exporter = BYOAIAnalysisExporter()

    private var options: BYOAIAnalysisExportOptions {
        BYOAIAnalysisExportOptions(
            format: format,
            window: window,
            includeActiveLimitations: includeActiveLimitations
        )
    }

    private var result: BYOAIAnalysisExportResult {
        exporter.export(
            sessions: sessions,
            exercises: exercises,
            displayUnit: displayUnit,
            limitations: activeLimitations,
            options: options
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(BYOAIAnalysisExportPresentation.localCaption)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    pickerBlock
                    limitationsToggle
                    estimateBlock
                    if result.isEmpty {
                        emptyWindowBanner
                    }
                    previewBlock
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(BYOAIAnalysisExportPresentation.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(BYOAIAnalysisExportPresentation.closeTitle) { dismiss() }
                        .carbideToolbarTextButton()
                        .accessibilityHint("Closes AI Analysis Export")
                }
            }
            .safeAreaInset(edge: .bottom) {
                actionBar
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: copiedTick)
        .accessibilityIdentifier(FitLogA11yID.byoaiExportSheet)
    }

    private var pickerBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(BYOAIAnalysisExportPresentation.formatPickerTitle, selection: $format) {
                ForEach(BYOAIAnalysisExportFormat.allCases) { item in
                    Text(item.pickerTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel(BYOAIAnalysisExportPresentation.formatPickerTitle)

            Picker(BYOAIAnalysisExportPresentation.windowPickerTitle, selection: $window) {
                ForEach(BYOAIAnalysisLookbackWindow.allCases) { item in
                    Text(item.pickerTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel(BYOAIAnalysisExportPresentation.windowPickerTitle)
        }
    }

    private var limitationsToggle: some View {
        Toggle(isOn: $includeActiveLimitations) {
            VStack(alignment: .leading, spacing: 4) {
                Text(BYOAIAnalysisExportPresentation.limitationsToggleTitle)
                    .font(.body)
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(BYOAIAnalysisExportPresentation.fitnessDisclaimer)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(FitlogPalette.accent)
        .accessibilityLabel(BYOAIAnalysisExportPresentation.limitationsToggleTitle)
        .accessibilityHint(BYOAIAnalysisExportPresentation.limitationsToggleHint)
        .accessibilityIdentifier(FitLogA11yID.byoaiExportLimitationsToggle)
    }

    private var estimateBlock: some View {
        Text(
            BYOAIAnalysisExportPresentation.estimateLabel(
                sessionCount: result.sessionCount,
                characterCount: result.characterCount
            )
        )
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(FitlogPalette.primaryText)
        .accessibilityIdentifier(FitLogA11yID.byoaiExportEstimate)
        .accessibilityLabel(
            BYOAIAnalysisExportPresentation.estimateLabel(
                sessionCount: result.sessionCount,
                characterCount: result.characterCount
            )
        )
    }

    private var emptyWindowBanner: some View {
        Text(BYOAIAnalysisExportPresentation.emptyWindowMessage(weeks: window.weeks))
            .font(.subheadline)
            .foregroundStyle(FitlogPalette.caution)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(FitLogA11yID.byoaiExportEmptyState)
    }

    private var previewBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(BYOAIAnalysisExportPresentation.previewTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .accessibilityAddTraits(.isHeader)
            Text(result.previewSnippet)
                .font(.footnote.monospaced())
                .foregroundStyle(FitlogPalette.primaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .carbideCardChrome()
                .accessibilityIdentifier(FitLogA11yID.byoaiExportPreview)
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                UIPasteboard.general.string = result.text
                copiedTick += 1
                showCopied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    showCopied = false
                }
            } label: {
                Text(showCopied ? BYOAIAnalysisExportPresentation.copiedTitle : BYOAIAnalysisExportPresentation.copyTitle)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.carbideProminent)
            .accessibilityLabel(
                showCopied ? BYOAIAnalysisExportPresentation.copiedTitle : BYOAIAnalysisExportPresentation.copyTitle
            )
            .accessibilityHint(BYOAIAnalysisExportPresentation.copyHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(FitLogA11yID.byoaiExportCopy)

            ShareLink(item: result.text) {
                Text(BYOAIAnalysisExportPresentation.shareTitle)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(FitlogPalette.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(FitlogPalette.cardBorder, lineWidth: 1)
                    )
            }
            .accessibilityLabel(BYOAIAnalysisExportPresentation.shareTitle)
            .accessibilityHint(BYOAIAnalysisExportPresentation.shareHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(FitLogA11yID.byoaiExportShare)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(FitlogPalette.canvas)
    }
}

#Preview("AI Analysis Export") {
    BYOAIAnalysisExportSheet(
        sessions: [],
        exercises: [],
        displayUnit: .pounds,
        activeLimitations: []
    )
}

#Preview("AI Analysis Export dark") {
    BYOAIAnalysisExportSheet(
        sessions: [],
        exercises: [],
        displayUnit: .kilograms,
        activeLimitations: []
    )
    .preferredColorScheme(.dark)
}
