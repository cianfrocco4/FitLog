//
//  ConsistencyLockHomeStatusView.swift
//  FitLog
//
//  Robinhood-style hairline Home status while Consistency Lock is active.
//

import SwiftUI

struct ConsistencyLockHomeStatusView: View {
    let window: ConsistencyLockWindow
    var calendar: Calendar = .current
    var onManage: () -> Void
    var onResume: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hairline
            HStack(alignment: .center, spacing: 12) {
                Button(action: onManage) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ConsistencyLockCopy.homeHeadline(reason: window.reason))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FitlogPalette.accent)
                        Text(ConsistencyLockCopy.homeDetail(plannedEndDate: window.plannedEndDate, calendar: calendar))
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ConsistencyLockPresentation.homeAccessibilityLabel(window: window, calendar: calendar))
                .accessibilityHint(ConsistencyLockCopy.homeHint)
                .accessibilityAddTraits(.isButton)

                Button(ConsistencyLockCopy.resume, action: onResume)
                    .font(.caption.weight(.semibold))
                    .accessibilityLabel(ConsistencyLockCopy.resume)
                    .accessibilityHint("Ends the current pause so training counts normally again")
                    .accessibilityAddTraits(.isButton)
            }
            .padding(.vertical, 10)
            hairline
        }
        .accessibilityElement(children: .contain)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Active travel lock") {
    ConsistencyLockHomeStatusView(
        window: ConsistencyLockWindow(
            startDate: Date(),
            plannedEndDate: Calendar.current.date(byAdding: .day, value: 5, to: Date()),
            reason: .travel
        ),
        onManage: {},
        onResume: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("Active lock dark") {
    ConsistencyLockHomeStatusView(
        window: ConsistencyLockWindow(
            startDate: Date(),
            reason: .plannedBreak
        ),
        onManage: {},
        onResume: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}
#endif
