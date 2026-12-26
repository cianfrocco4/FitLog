//
//  WorkoutSharePreviewSheet.swift
//  FitLog
//
//  Compact preview for the completion Image action. Sharing stays one tap from here.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WorkoutSharePreviewSheet: View {
    let summary: WorkoutCompletionSummary
    let displayUnit: WeightDisplayUnit

    @State private var variant: ShareCardVariant
    @State private var format: ShareCardFormat
    @State private var transparentBackground = false
    @State private var showReadiness = ShareCardReadiness.includeByDefault
    @State private var showQRCode = ShareCardCopy.showQRCodeByDefault
    @State private var shareHapticTick = 0
    @Environment(\.dismiss) private var dismiss
    #if canImport(UIKit)
    @State private var activityItems: [Any] = []
    @State private var showActivitySheet = false
    #endif

    init(summary: WorkoutCompletionSummary, displayUnit: WeightDisplayUnit) {
        self.summary = summary
        self.displayUnit = displayUnit
        _variant = State(initialValue: summary.automaticShareVariant)
        _format = State(initialValue: ShareCardFormat.default)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                        cardPreview
                            .frame(maxWidth: .infinity)
                        variantChips
                        formatChips
                        readinessToggle
                        if format == .story9x16 {
                            Toggle(isOn: $transparentBackground) {
                                Text("Transparent background")
                                    .font(.subheadline.weight(.medium))
                            }
                            .tint(FitlogPalette.ice)
                            .accessibilityIdentifier(FitLogA11yID.shareTransparentBackground)
                            .accessibilityHint("Exports the story card without a solid background. Off keeps the obsidian card.")
                        }
                    }
                    .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                    .padding(.bottom, CarbideSpacing.xs)
                }
                shareButton
                    .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                    .padding(.top, CarbideSpacing.xs)
                    .padding(.bottom, CarbideSpacing.sm)
            }
            .navigationTitle("Share workout")
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(FitLogA11yID.sharePreview)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier(FitLogA11yID.shareClose)
                        .accessibilityHint("Closes the share preview")
                        .carbideToolbarTextButton()
                }
            }
            .sensoryFeedback(.selection, trigger: variant)
            .sensoryFeedback(.selection, trigger: format)
            .onAppear {
                ShareFunnelAnalytics.recordPreviewOpened(variant: variant, format: format)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #if canImport(UIKit)
        .sheet(isPresented: $showActivitySheet) {
            ActivityShareSheet(
                items: activityItems,
                variant: variant,
                format: format,
                channel: .image
            )
                .ignoresSafeArea()
        }
        #endif
    }

    private var cardPreview: some View {
        ViewThatFits(in: .vertical) {
            scaledCard(maxHeight: 280)
            scaledCard(maxHeight: 220)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, CarbideSpacing.xxs)
    }

    private func scaledCard(maxHeight: CGFloat) -> some View {
        let size = format.pointSize
        let scale = min(1, maxHeight / size.height, 340 / size.width)
        return Color.clear
            .frame(width: size.width * scale, height: size.height * scale)
            .overlay(alignment: .top) {
                WorkoutShareCardView(
                    summary: summary,
                    displayUnit: displayUnit,
                    variant: variant,
                    format: format,
                    opaqueBackground: !transparentBackground,
                    includeReadiness: showReadiness,
                    showQRCode: format == .story9x16 && showQRCode
                )
                .scaleEffect(scale, anchor: .top)
            }
            .clipped()
            .accessibilityElement(children: .contain)
    }

    private var readinessToggle: some View {
        Toggle(isOn: $showReadiness) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Show Readiness")
                    .font(.subheadline.weight(.medium))
                Text(
                    summary.hasShareableReadiness
                        ? "Adds today's readiness score to this card."
                        : "No readiness score is available for this workout."
                )
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
        .disabled(!summary.hasShareableReadiness)
        .accessibilityIdentifier(FitLogA11yID.shareReadiness)
        .tint(FitlogPalette.ice)
        .accessibilityHint(
            summary.hasShareableReadiness
                ? "Includes today's readiness score on the shared card. Off by default."
                : "Unavailable because this workout has no readiness score."
        )
    }

    private var variantChips: some View {
        chipRow(
            title: "Card",
            items: summary.shareVariantChoices
        ) { choice in
            chip(
                title: choice.chipTitle,
                hint: choice.chipHint,
                identifier: variantIdentifier(choice),
                selected: variant == choice
            ) {
                variant = choice
            }
        }
    }

    private var formatChips: some View {
        chipRow(title: "Format", items: Array(ShareCardFormat.allCases)) { choice in
            chip(
                title: choice.chipTitle,
                hint: choice.chipHint,
                identifier: formatIdentifier(choice),
                selected: format == choice
            ) {
                format = choice
                if choice != .story9x16 {
                    transparentBackground = false
                }
            }
        }
    }

    private func chipRow<Item: Identifiable, Chip: View>(
        title: String,
        items: [Item],
        @ViewBuilder chip: @escaping (Item) -> Chip
    ) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CarbideSpacing.xs) {
                    ForEach(items) { item in
                        chip(item)
                    }
                }
            }
        }
    }

    private func variantIdentifier(_ choice: ShareCardVariant) -> String {
        switch choice {
        case .summary: return FitLogA11yID.shareVariantSummary
        case .prCelebration: return FitLogA11yID.shareVariantPR
        case .milestone: return FitLogA11yID.shareVariantMilestone
        }
    }

    private func formatIdentifier(_ choice: ShareCardFormat) -> String {
        switch choice {
        case .story9x16: return FitLogA11yID.shareFormatStory
        case .portrait4x5: return FitLogA11yID.shareFormatPost
        case .square1x1: return FitLogA11yID.shareFormatSquare
        }
    }

    private func chip(title: String, hint: String, identifier: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                .foregroundStyle(selected ? FitlogPalette.obsidian : FitlogPalette.primaryText)
                .background(
                    Capsule().fill(selected ? FitlogPalette.ice : FitlogPalette.card)
                )
                .overlay(
                    Capsule().strokeBorder(selected ? Color.clear : FitlogPalette.cardBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(selected ? .isSelected : AccessibilityTraits())
    }

    private var shareButton: some View {
        Button {
            shareImage()
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .carbideRowTitle()
                .frame(maxWidth: .infinity)
                .padding(.vertical, CarbideSpacing.rowVerticalPadding)
        }
        .buttonStyle(.carbideProminent)
        .controlSize(.large)
        .accessibilityIdentifier(FitLogA11yID.shareSend)
        .accessibilityLabel("Share image")
        .accessibilityHint("Opens the share sheet with this workout card and a caption")
        .sensoryFeedback(.success, trigger: shareHapticTick)
    }

    #if canImport(UIKit)
    @MainActor
    private func shareImage() {
        guard let image = WorkoutShareCardRenderer.image(
            summary: summary,
            displayUnit: displayUnit,
            variant: variant,
            format: format,
            opaqueBackground: format == .story9x16 ? !transparentBackground : true,
            includeReadiness: showReadiness && summary.hasShareableReadiness,
            showQRCode: format == .story9x16 && showQRCode
        ) else { return }
        activityItems = [
            image,
            summary.shareCaption(
                displayUnit: displayUnit,
                includeReadiness: showReadiness && summary.hasShareableReadiness
            )
        ]
        shareHapticTick += 1
        showActivitySheet = true
    }
    #else
    private func shareImage() {}
    #endif
}

#if canImport(UIKit)
enum WorkoutShareCardRenderer {
    @MainActor
    static func image(
        summary: WorkoutCompletionSummary,
        displayUnit: WeightDisplayUnit,
        variant: ShareCardVariant,
        format: ShareCardFormat,
        opaqueBackground: Bool,
        includeReadiness: Bool = false,
        showQRCode: Bool = ShareCardCopy.showQRCodeByDefault
    ) -> UIImage? {
        let card = WorkoutShareCardView(
            summary: summary,
            displayUnit: displayUnit,
            variant: variant,
            format: format,
            opaqueBackground: opaqueBackground,
            includeReadiness: includeReadiness,
            showQRCode: showQRCode
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = ShareCardFormat.exportScale
        renderer.proposedSize = ProposedViewSize(
            width: format.pointSize.width,
            height: format.pointSize.height
        )
        renderer.isOpaque = opaqueBackground
        return renderer.uiImage
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    var variant: ShareCardVariant = .summary
    var format: ShareCardFormat? = nil
    var channel: ShareFunnelChannel = .text

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        configurePopover(controller)
        configureCompletion(controller)
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {
        configurePopover(controller)
        configureCompletion(controller)
    }

    private func configureCompletion(_ controller: UIActivityViewController) {
        let variant = variant
        let format = format
        let channel = channel
        controller.completionWithItemsHandler = { _, completed, _, _ in
            Task { @MainActor in
                ShareFunnelAnalytics.recordShareCompleted(
                    completed: completed,
                    variant: variant,
                    format: format,
                    channel: channel
                )
            }
        }
    }

    /// iPhone and iPad both ship. Without a source rect the iPad share popover crashes.
    private func configurePopover(_ controller: UIActivityViewController) {
        guard let popover = controller.popoverPresentationController else { return }
        popover.sourceView = controller.view
        let bounds = controller.view.bounds
        popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 1, height: 1)
        popover.permittedArrowDirections = []
    }
}
#endif

#Preview("Preview sheet") {
    WorkoutSharePreviewSheet(
        summary: WorkoutShareCardPreviewData.withPRs,
        displayUnit: .pounds
    )
}
