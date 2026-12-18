//
//  DailyAdjustApplier.swift
//  FitLog
//
//  Applies accepted DailyAdjustmentProposal changes to today's plan.
//

import Foundation

enum DailyAdjustApplier {
    @MainActor
    static func apply(
        _ proposal: DailyAdjustmentProposal,
        dataVM: DataManager,
        dayKey: String,
        overlayStore: ReadinessDailyPlanOverlayStore = .shared
    ) -> String {
        var applied: [String] = []
        for change in proposal.changes {
            switch change.kind {
            case .makeLighter:
                // Only `.flexDay` substitutes a lighter template. `.skip` (and compress/shift)
                // turn a busy day into rest, which would drop today's workout.
                if dataVM.dynamicProgramState?.program.busyDayPolicy == .flexDay {
                    // The flex template is already about half volume. A leftover overlay would halve it again.
                    overlayStore.revert(dayKey: dayKey)
                    dataVM.setDynamicProgramBusyDay(dayKey: dayKey, isBusy: true)
                    applied.append("Marked today as a lighter flex day.")
                } else {
                    overlayStore.acceptHalfVolume(dayKey: dayKey)
                    applied.append("Today's targets are lighter. Your scheduled workout stays on the plan.")
                }
            case .markRest:
                dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest, planRef: nil)
                applied.append("Today marked as rest in your plan.")
            case .keepAsPlanned:
                applied.append("Kept today's plan as scheduled.")
            case .swapFocusNote:
                applied.append(change.detail)
            }
        }
        if applied.isEmpty {
            return "No plan changes were applied."
        }
        return applied.joined(separator: " ")
    }
}
