//
//  WeeklyMomentumShareCardView.swift
//  FitLog
//
//  Dark-canvas Carbide momentum card for the weekly recap share sheet.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WeeklyMomentumShareCardView: View {
    let model: WeeklyMomentumShareCardModel
    var format: ShareCardFormat = .portrait4x5
    var showQRCode: Bool = WeeklyMomentumShareCardCopy.showQRCodeByDefault

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 12)
            heroMetrics
            Spacer(minLength: 12)
            footer
        }
        .padding(format.contentInsets)
        .frame(width: format.pointSize.width, height: format.pointSize.height, alignment: .topLeading)
        .background(ShareCardCopy.canvas)
        .overlay {
            Rectangle()
                .strokeBorder(FitlogPalette.hairline, lineWidth: 1)
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapShareCard)
        .accessibilityLabel(accessibilitySummary)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(AppBrand.wordmark)
                .font(.system(size: 13, weight: .semibold))
                .tracking(2.4)
                .foregroundStyle(FitlogPalette.titanium)
            Text(model.headline)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(FitlogPalette.titanium)
                .minimumScaleFactor(0.7)
                .lineLimit(2)
            Text(model.weekRangeLine.isEmpty ? model.weekKey : model.weekRangeLine)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(FitlogPalette.steel)
            HStack(spacing: 8) {
                badge(model.streakBadge, tint: FitlogPalette.ice)
                if let consistency = model.consistencyBadge {
                    badge(consistency, tint: FitlogPalette.emerald)
                }
            }
        }
    }

    private var heroMetrics: some View {
        VStack(alignment: .leading, spacing: 14) {
            metric(value: model.sessionsValue, caption: model.sessionsCaption)
            metric(value: model.volumeValue, caption: model.volumeCaption)
            HStack(alignment: .top, spacing: 16) {
                metric(value: model.prValue, caption: "personal records")
                metric(value: model.musclesValue, caption: "top muscles")
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text(model.footerBrand)
                .font(.system(size: 14, weight: .semibold))
                .tracking(2.2)
                .foregroundStyle(FitlogPalette.titanium)
            Text(model.footerStoreLine)
                .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .semibold))
                .foregroundStyle(ShareCardCopy.ice)
            Text(ShareCardCopy.footerSearchLine)
                .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .medium))
                .foregroundStyle(FitlogPalette.steel)
            Text(model.footerAppStoreURLLine)
                .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .medium))
                .foregroundStyle(FitlogPalette.steel)
            #if canImport(UIKit)
            if showQRCode, let qrImage = qrImage {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }
            #endif
        }
        .frame(maxWidth: .infinity)
    }

    private func metric(value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(FitlogPalette.titanium)
                .minimumScaleFactor(0.6)
                .lineLimit(2)
            Text(caption)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(FitlogPalette.steel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func badge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(FitlogPalette.obsidian)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(tint, in: Capsule())
    }

    private var accessibilitySummary: String {
        [
            AppBrand.name,
            model.headline,
            model.weekRangeLine.isEmpty ? model.weekKey : model.weekRangeLine,
            model.sessionsValue,
            model.sessionsCaption,
            model.volumeValue,
            model.volumeCaption,
            model.prValue,
            model.musclesValue,
            model.streakBadge,
            model.consistencyBadge,
            model.footerAppStoreURLLine
        ]
        .compactMap { $0 }
        .joined(separator: ". ")
    }

    #if canImport(UIKit)
    private var qrImage: UIImage? {
        ShareCardQRCode.makeImage(
            for: AppBrand.appStoreCampaignURL(campaign: WeeklyMomentumShareCardCopy.campaign)
        )
    }
    #endif
}

#if DEBUG
#Preview("Momentum card dark") {
    WeeklyMomentumShareCardView(
        model: WeeklyMomentumShareCardModel(
            weekKey: "2026-W52",
            weekRangeLine: "Dec 21–27",
            headline: "This week's momentum",
            sessionsValue: "4/5",
            sessionsCaption: "sessions vs plan",
            volumeValue: "12,400 lb",
            volumeCaption: "+8% vs last week",
            prValue: "2 PRs",
            musclesValue: "Chest · Lats · Quads",
            streakBadge: "12d streak",
            consistencyBadge: nil,
            footerBrand: AppBrand.wordmark,
            footerStoreLine: ShareCardCopy.footerStoreLine,
            footerAppStoreURLLine: ShareCardCopy.footerAppStoreURLLine,
            showQRCodeByDefault: false
        )
    )
    .preferredColorScheme(.dark)
}
#endif
