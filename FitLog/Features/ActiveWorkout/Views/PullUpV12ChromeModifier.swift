//
//  PullUpV12ChromeModifier.swift
//  FitLog
//
//  Warm-up / superset sheets, toast, and haptics kept out of the pull-up sheet body.
//

import SwiftUI

struct PullUpV12ChromeModifier: ViewModifier {
    @Binding var warmupPresentation: WarmupCalculatorPresentationToken?
    @Binding var pairingPresentation: SupersetPairingPresentationToken?
    let advanceNotice: SupersetAdvanceNotice?
    let toastMessage: String?
    let hapticTick: Int
    let onAdvance: (SupersetAdvanceNotice) -> Void
    let warmupSheet: (WarmupCalculatorPresentationToken) -> AnyView
    let pairingSheet: (SupersetPairingPresentationToken) -> AnyView

    func body(content: Content) -> some View {
        content
            .sheet(item: $warmupPresentation) { presentation in
                warmupSheet(presentation)
            }
            .sheet(item: $pairingPresentation) { presentation in
                pairingSheet(presentation)
            }
            .onChange(of: advanceNotice) { _, notice in
                guard let notice else { return }
                onAdvance(notice)
            }
            .overlay(alignment: .top) {
                if let toastMessage {
                    SupersetAdvanceToast(message: toastMessage)
                        .padding(.top, CarbideSpacing.xs)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: hapticTick)
    }
}

struct WarmupCalculatorPresentationToken: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
}

struct SupersetPairingPresentationToken: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
}

struct LoggedSetDropFooter: View {
    let showQuickAdd: Bool
    let showMiniRow: Bool
    let unit: WeightDisplayUnit
    @Binding var weightDisplay: Double
    @Binding var reps: Int
    let onQuickAdd: () -> Void
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        if showQuickAdd || showMiniRow {
            VStack(alignment: .leading, spacing: 6) {
                if showQuickAdd {
                    HStack {
                        InlineDropSetQuickAddButton(onTap: onQuickAdd)
                        Spacer()
                    }
                }
                if showMiniRow {
                    InlineDropSetMiniRow(
                        unit: unit,
                        weightDisplay: $weightDisplay,
                        reps: $reps,
                        onConfirm: onConfirm,
                        onCancel: onCancel
                    )
                }
            }
        }
    }
}
