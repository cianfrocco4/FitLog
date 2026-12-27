//
//  InlineNumericPillHitTarget.swift
//  FitLog
//
//  Expands the Weight / Reps pill so a tap on padding or chrome focuses the field.
//

import SwiftUI

extension View {
    /// Padded inline numeric pills include chrome outside the inner `UITextField`.
    /// Tapping that chrome should still focus the field for mid-set logging.
    func inlineNumericPillHitTarget(onFocus: @escaping () -> Void) -> some View {
        contentShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
            .simultaneousGesture(
                TapGesture().onEnded { onFocus() }
            )
    }
}
