//
//  EaseBackInOfferSheet.swift
//  FitLog
//
//  Optional opt-in after a training limitation is marked resolved.
//

import SwiftUI

struct EaseBackInOfferSheet: View {
    let offer: EaseBackInOffer
    var onStart: (Int) -> Void
    var onDecline: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(EaseBackInCopy.offerTitle)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .accessibilityAddTraits(.isHeader)

                    Text(offer.snapshot.regionTitle)
                        .font(.headline)
                        .foregroundStyle(FitlogPalette.primaryText)

                    Text(EaseBackInCopy.offerBody)
                        .font(.body)
                        .foregroundStyle(FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(EaseBackInCopy.recommendOnlyHint)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 10) {
                        Button(EaseBackInCopy.startThree) {
                            onStart(3)
                        }
                        .buttonStyle(.carbideProminent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityLabel(EaseBackInCopy.startThree)
                        .accessibilityHint("Starts an optional 3-session recommend-only ramp")
                        .accessibilityAddTraits(.isButton)

                        Button(EaseBackInCopy.startTwo) {
                            onStart(2)
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityLabel(EaseBackInCopy.startTwo)
                        .accessibilityHint("Starts an optional 2-session recommend-only ramp")
                        .accessibilityAddTraits(.isButton)

                        Button(EaseBackInCopy.notNow, action: onDecline)
                            .font(.body)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityLabel(EaseBackInCopy.notNow)
                            .accessibilityHint("Resolves the limitation without starting a ramp")
                            .accessibilityAddTraits(.isButton)
                    }

                    Text(EaseBackInCopy.clinicianNotice)
                        .font(.footnote)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(EaseBackInCopy.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(EaseBackInCopy.disclaimer)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(EaseBackInCopy.offerTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDecline)
                        .carbideToolbarTextButton()
                        .accessibilityHint("Closes without starting a ramp")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.easeBackInOfferSheet)
    }
}

struct EaseBackInActiveBanner: View {
    let ramp: EaseBackInRamp
    var onEnd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(EaseBackInCopy.activeBannerTitle)
                .font(.headline)
                .foregroundStyle(FitlogPalette.primaryText)
            Text(ramp.snapshot.regionTitle)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            Text(EaseBackInCopy.activeBannerDetail(remainingSessions: ramp.remainingSessions))
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(EaseBackInCopy.endRamp, action: onEnd)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(minHeight: 44)
                .accessibilityLabel("End Ease back in ramp")
                .accessibilityHint("Stops recommend-only return-to-lifting guidance")
                .accessibilityAddTraits(.isButton)
            Text(EaseBackInCopy.disclaimer)
                .font(.footnote)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.easeBackInActiveBanner)
    }
}

struct EaseBackInNoticeView: View {
    let notice: EaseBackInNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(notice.headline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.amber)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.whyLine)
                .font(.caption2)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(notice.detail)
                .font(.caption2)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice.accessibilityLabel)
    }
}

extension View {
    /// Presents the optional Ease back in offer when a limitation was just resolved.
    func easeBackInOfferPresentation() -> some View {
        modifier(EaseBackInOfferPresentationModifier())
    }
}

private struct EaseBackInOfferPresentationModifier: ViewModifier {
    @Environment(EaseBackInRampModel.self) private var rampModel

    func body(content: Content) -> some View {
        content
            .sheet(item: pendingOfferBinding) { offer in
                EaseBackInOfferSheet(
                    offer: offer,
                    onStart: { count in
                        rampModel.startPendingOffer(sessionCount: count)
                    },
                    onDecline: {
                        rampModel.declinePendingOffer()
                    }
                )
            }
    }

    private var pendingOfferBinding: Binding<EaseBackInOffer?> {
        Binding(
            get: { rampModel.pendingOffer },
            set: { newValue in
                if newValue == nil, rampModel.pendingOffer != nil {
                    rampModel.declinePendingOffer()
                }
            }
        )
    }
}

#if DEBUG
#Preview("Ease back in offer") {
    EaseBackInOfferSheet(
        offer: EaseBackInOffer(
            snapshot: EaseBackInLimitationSnapshot(
                limitation: TrainingLimitation(region: .shoulder, mode: .modifyCapLoad, status: .resolved)
            ),
            offeredAt: Date()
        ),
        onStart: { _ in },
        onDecline: {}
    )
}

#Preview("Ease back in notice dark") {
    EaseBackInNoticeView(
        notice: EaseBackInNotice(
            headline: EaseBackInCopy.headline(regionTitle: "Shoulder"),
            whyLine: EaseBackInCopy.whyLine(regionTitle: "Shoulder", remainingSessions: 3),
            detail: EaseBackInCopy.disclaimer,
            accessibilityLabel: "Ease back in"
        )
    )
    .padding()
    .preferredColorScheme(.dark)
}
#endif
