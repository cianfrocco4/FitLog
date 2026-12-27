//
//  HistoryChartCard.swift
//  FitLog
//

import SwiftUI

struct HistoryChartCard<Content: View>: View {
    let title: String
    var infoAction: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                if let infoAction {
                    Button(action: infoAction) {
                        Image(systemName: "info.circle")
                            .carbideCaption()
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Volume calculation info")
                }
            }
            content()
        }
        .padding(.vertical, CarbideSpacing.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
