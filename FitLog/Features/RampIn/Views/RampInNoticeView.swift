//
//  RampInNoticeView.swift
//  FitLog
//

import SwiftUI

struct RampInNoticeView: View {
    let notice: RampInNotice

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
            Text(notice.headline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.caution)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.whyLine)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.detail)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice.accessibilityLabel)
        .accessibilityIdentifier(FitLogA11yID.rampInWorkoutCue)
    }
}

#if DEBUG
#Preview("Ramp-in notice") {
    RampInNoticeView(
        notice: RampInNotice(
            headline: RampInCopy.headline(),
            whyLine: RampInCopy.whyLine(remainingSessions: 3),
            detail: RampInCopy.recommendOnlyHint,
            accessibilityLabel: RampInCopy.headline()
        )
    )
    .padding()
}
#endif
