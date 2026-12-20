//
//  LimitationBadge.swift
//  FitLog
//

import SwiftUI

struct LimitationBadge: View {
    let model: LimitationBadgeModel

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: iconName)
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(model.label)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(foreground)
        .background(foreground.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(foreground.opacity(0.28), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityAddTraits(.isStaticText)
    }

    private var iconName: String {
        switch model.mode {
        case .avoid: return "hand.raised.fill"
        case .modifyCapLoad: return "gauge.with.dots.needle.33percent"
        }
    }

    private var foreground: Color {
        switch model.mode {
        case .avoid: return FitlogPalette.coral
        case .modifyCapLoad: return FitlogPalette.amber
        }
    }
}

#if DEBUG
#Preview("Avoid badge") {
    LimitationBadge(model: .avoid(regions: [.shoulder]))
        .padding()
}

#Preview("Modify badge dark") {
    LimitationBadge(model: .modify(regions: [.knee, .hip]))
        .padding()
        .preferredColorScheme(.dark)
}

#Preview("Avoid badge large type") {
    LimitationBadge(model: .avoid(regions: [.lowerBack]))
        .padding()
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
