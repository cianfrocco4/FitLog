//
//  RoutineSharingPlanControls.swift
//  FitLog
//
//  Import and share entry points for Plan → Programs & Routines.
//

import SwiftUI
import UniformTypeIdentifiers

struct RoutineSharingPlanControls: View {
    var canShareProgram: Bool
    var shareProgramURL: URL?
    var shareProgramLink: String?
    var onImportFile: () -> Void
    var onPasteLink: () -> Void
    var onCopyProgramLink: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text("Share & import")
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                controlRow(
                    title: "Import routine or program",
                    subtitle: "JSON file",
                    systemImage: "square.and.arrow.down",
                    hint: "Opens a file picker. Nothing is saved until you confirm the preview.",
                    action: onImportFile
                )
                divider
                controlRow(
                    title: "Paste share link",
                    subtitle: "carbide://import",
                    systemImage: "link",
                    hint: "Validates a Carbide share link and shows a preview.",
                    action: onPasteLink
                )
                if canShareProgram {
                    divider
                    if let shareProgramURL {
                        ShareLink(item: shareProgramURL) {
                            rowLabel(
                                title: "Share program file",
                                subtitle: "JSON",
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        .accessibilityHint("Shares this program as a Carbide JSON file")
                    }
                    if shareProgramLink != nil {
                        divider
                        controlRow(
                            title: "Copy program link",
                            subtitle: "Share link",
                            systemImage: "doc.on.doc",
                            hint: "Copies a Carbide share link for this program.",
                            action: onCopyProgramLink
                        )
                    }
                }
            }
            .carbideCardChrome()
            .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        }
        .padding(.top, CarbideSpacing.md)
        .accessibilityIdentifier(FitLogA11yID.routineSharingPlanControls)
    }

    private var divider: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: CarbideSpacing.hairlineDividerHeight)
            .padding(.leading, 56)
            .accessibilityHidden(true)
    }

    private func controlRow(
        title: String,
        subtitle: String,
        systemImage: String,
        hint: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            rowLabel(title: title, subtitle: subtitle, systemImage: systemImage)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(hint)
    }

    private func rowLabel(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(alignment: .center, spacing: CarbideSpacing.sm) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(title)
                    .carbideBody()
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(subtitle)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            Spacer(minLength: CarbideSpacing.xs)
        }
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.vertical, CarbideSpacing.rowVerticalPadding)
        .carbideTapTarget()
        .contentShape(Rectangle())
    }
}
