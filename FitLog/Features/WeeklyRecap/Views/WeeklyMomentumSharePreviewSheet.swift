//
//  WeeklyMomentumSharePreviewSheet.swift
//  FitLog
//
//  Preview and native share sheet for the weekly momentum card.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WeeklyMomentumSharePreviewSheet: View {
    let recap: WeeklyRecap
    let displayUnit: WeightDisplayUnit

    @State private var format: ShareCardFormat = .portrait4x5
    @State private var showQRCode = WeeklyMomentumShareCardCopy.showQRCodeByDefault
    @State private var shareHapticTick = 0
    @Environment(\.dismiss) private var dismiss
    #if canImport(UIKit)
    @State private var activityItems: [Any] = []
    @State private var showActivitySheet = false
    #endif

    private var model: WeeklyMomentumShareCardModel {
        WeeklyMomentumShareCardModel.make(from: recap, unit: displayUnit)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        cardPreview
                            .frame(maxWidth: .infinity)
                        formatChips
                        if format == .story9x16 {
                            Toggle(isOn: $showQRCode) {
                                Text("Show QR code")
                                    .font(.subheadline.weight(.medium))
                            }
                            .tint(FitlogPalette.ice)
                            .accessibilityIdentifier(FitLogA11yID.weeklyRecapShareQR)
                            .accessibilityHint("Adds an App Store QR code to the story card. Off by default.")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                shareButton
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Share momentum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .accessibilityHint("Closes the momentum card preview")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapSharePreview)
        #if canImport(UIKit)
        .sheet(isPresented: $showActivitySheet) {
            ActivityShareSheet(
                items: activityItems,
                variant: .summary,
                format: format,
                channel: .image
            )
            .ignoresSafeArea()
        }
        #endif
    }

    private var cardPreview: some View {
        let size = format.pointSize
        let scale = min(1, 280 / size.height, 340 / size.width)
        return Color.clear
            .frame(width: size.width * scale, height: size.height * scale)
            .overlay(alignment: .top) {
                WeeklyMomentumShareCardView(
                    model: model,
                    format: format,
                    showQRCode: format == .story9x16 && showQRCode
                )
                .scaleEffect(scale, anchor: .top)
            }
            .clipped()
    }

    private var formatChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Format")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ShareCardFormat.allCases) { choice in
                        Button {
                            format = choice
                            if choice != .story9x16 {
                                showQRCode = WeeklyMomentumShareCardCopy.showQRCodeByDefault
                            }
                        } label: {
                            Text(choice.chipTitle)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(minHeight: 44)
                                .background(
                                    format == choice ? FitlogPalette.ice : FitlogPalette.card,
                                    in: Capsule()
                                )
                                .foregroundStyle(format == choice ? FitlogPalette.obsidian : FitlogPalette.primaryText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.chipTitle)
                        .accessibilityHint(choice.chipHint)
                        .accessibilityAddTraits(format == choice ? [.isButton, .isSelected] : .isButton)
                    }
                }
            }
        }
    }

    private var shareButton: some View {
        Button(action: shareImage) {
            Label("Share", systemImage: "square.and.arrow.up")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
        }
        .buttonStyle(.carbideProminent)
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapShareSend)
        .accessibilityLabel("Share momentum card")
        .accessibilityHint("Opens the share sheet with this weekly card")
        .sensoryFeedback(.success, trigger: shareHapticTick)
    }

    #if canImport(UIKit)
    @MainActor
    private func shareImage() {
        let card = WeeklyMomentumShareCardView(
            model: model,
            format: format,
            showQRCode: format == .story9x16 && showQRCode
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = ShareCardFormat.exportScale
        renderer.proposedSize = ProposedViewSize(
            width: format.pointSize.width,
            height: format.pointSize.height
        )
        renderer.isOpaque = true
        guard let image = renderer.uiImage else { return }
        activityItems = [
            image,
            AppBrand.storeCreditLine(campaign: WeeklyMomentumShareCardCopy.campaign)
        ]
        shareHapticTick += 1
        showActivitySheet = true
    }
    #else
    private func shareImage() {}
    #endif
}
