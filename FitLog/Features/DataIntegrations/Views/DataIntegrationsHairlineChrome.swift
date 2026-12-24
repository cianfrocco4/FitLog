//
//  DataIntegrationsHairlineChrome.swift
//  FitLog
//
//  Shared hairline section chrome for Data & Integrations.
//

import SwiftUI

struct DataIntegrationsHairlineSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

struct DataIntegrationsHairlineRow<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}

struct DataIntegrationsHairlineButton: View {
    let title: String
    var detail: String? = nil
    var value: String? = nil
    let systemImage: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(role == .destructive ? FitlogPalette.destructive : FitlogPalette.accent)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(role == .destructive ? FitlogPalette.destructive : FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 8)

                if let value, !value.isEmpty {
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .multilineTextAlignment(.trailing)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview("Hairline switch row") {
    DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.switchSectionTitle) {
        DataIntegrationsHairlineRow {
            DataIntegrationsHairlineButton(
                title: DataAndIntegrationsPresentation.switchTitle,
                detail: DataAndIntegrationsPresentation.switchDetail,
                systemImage: "square.and.arrow.down",
                action: {}
            )
        }
    }
    .padding()
    .carbideScreen()
}

#Preview("Hairline switch row dark") {
    DataIntegrationsHairlineSection(title: DataAndIntegrationsPresentation.backupsSectionTitle) {
        Text(LocalBackupFreshnessPresentation.justNow)
            .font(.title3.weight(.semibold))
            .foregroundStyle(FitlogPalette.primaryText)
            .padding(.vertical, 8)
    }
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}
