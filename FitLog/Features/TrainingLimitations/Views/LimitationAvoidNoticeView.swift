//
//  LimitationAvoidNoticeView.swift
//  FitLog
//

import SwiftUI

struct LimitationAvoidNoticeView: View {
    let notice: LimitationNotice
    var onSwap: () -> Void
    var onManage: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(notice.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.coral)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Swap", action: onSwap)
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Swap exercise")
                    .accessibilityHint("Opens the swap picker for this exercise. Logged sets stay until you confirm.")
                    .accessibilityAddTraits(.isButton)
                Button("Manage limitations", action: onManage)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Manage limitations")
                    .accessibilityHint("Opens Training Limitations")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.coral.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(notice.accessibilityLabel)
    }
}

struct LimitationModifyNoticeView: View {
    let notice: LimitationNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(notice.headline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.amber)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice.accessibilityLabel)
    }
}

#if DEBUG
#Preview("Avoid notice") {
    LimitationAvoidNoticeView(
        notice: LimitationNotice(
            mode: .avoid,
            regions: [.shoulder],
            headline: "Flagged to avoid (Shoulder) — swap exercise",
            detail: LimitationCopy.clinicianNotice,
            accessibilityLabel: "Flagged to avoid, Shoulder limitation"
        ),
        onSwap: {},
        onManage: {}
    )
    .padding()
}

#Preview("Modify notice dark") {
    LimitationModifyNoticeView(
        notice: LimitationNotice(
            mode: .modifyCapLoad,
            regions: [.knee],
            headline: "Modify / cap load (Knee) — hold last load.",
            detail: LimitationCopy.clinicianNotice,
            accessibilityLabel: "Modify / cap load, Knee limitation"
        )
    )
    .padding()
    .preferredColorScheme(.dark)
}
#endif
