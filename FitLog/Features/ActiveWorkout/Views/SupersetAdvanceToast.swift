//
//  SupersetAdvanceToast.swift
//  FitLog
//
//  Brief inline pill after a mid-round or end-of-round superset advance.
//

import SwiftUI

struct SupersetAdvanceToast: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.blue.opacity(0.35), lineWidth: 1))
            .accessibilityLabel(message)
            .accessibilityAddTraits(.updatesFrequently)
    }
}
