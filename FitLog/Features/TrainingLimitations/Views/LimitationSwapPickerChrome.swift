//
//  LimitationSwapPickerChrome.swift
//  FitLog
//
//  Shared swap-picker chrome for saved training limitations.
//

import SwiftUI

struct LimitationSwapBanner: View {
    var onManage: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LimitationCopy.matchesSavedLimitation)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Manage limitations", action: onManage)
                .buttonStyle(.bordered)
                .accessibilityLabel("Manage limitations")
                .accessibilityHint("Opens Training Limitations")
                .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }
}

struct LimitationFlaggedFooterRow: View {
    let hiddenCount: Int
    let isExpanded: Bool
    var onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack {
                Text("\(hiddenCount) hidden by your limitations")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("\(hiddenCount) hidden by your limitations")
        .accessibilityHint(isExpanded ? "Hides flagged exercises" : "Shows exercises flagged by your limitations")
        .accessibilityAddTraits(.isButton)
    }
}

struct LimitationSwapEmptyState: View {
    var body: some View {
        Text("No alternatives outside your limitations for this muscle. You can still search all exercises.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("No alternatives outside your limitations for this muscle. You can still search all exercises.")
    }
}

struct LimitationsSummaryPill: View {
    let text: String
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text(text)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FitlogPalette.amber.opacity(0.16), in: Capsule())
                .foregroundStyle(FitlogPalette.amber)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityHint("Opens Training Limitations")
        .accessibilityAddTraits(.isButton)
    }
}

#if DEBUG
#Preview("Swap banner") {
    LimitationSwapBanner(onManage: {})
        .padding()
}

#Preview("Hidden footer") {
    LimitationFlaggedFooterRow(hiddenCount: 3, isExpanded: false, onToggle: {})
        .padding()
        .preferredColorScheme(.dark)
}
#endif
