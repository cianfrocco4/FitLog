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
        overlayStore: ReadinessDailyPlanOverlayStore? = nil
    ) -> String {
        let overlayStore = overlayStore ?? .shared
        var applied: [String] = []
        for change in proposal.changes {
            switch change.kind {
            case .makeLighter:
                // Only `.flexDay` substitutes a lighter template, and only when that template
                // is what today will actually show. A day override is resolved first, so marking
                // the dynamic day busy would not lighten it — clearing the overlay would leave
                // full volume. `.skip` (and compress/shift) turn a busy day into rest.
                if flexTemplateWouldReplaceToday(dataVM: dataVM, dayKey: dayKey) {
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

    /// True when marking `dayKey` busy under `.flexDay` changes the workout the user will see.
    /// Schedule overrides win over the dynamic program, and a non-training day never becomes flex.
    @MainActor
    static func flexTemplateWouldReplaceToday(dataVM: DataManager, dayKey: String, calendar: Calendar = .current) -> Bool {
        guard var state = dataVM.dynamicProgramState, state.program.busyDayPolicy == .flexDay else { return false }
        guard let date = TrainingProgramState.date(fromDayKey: dayKey, calendar: calendar) else { return false }
        let schedule = TrainingScheduleEngine(calendar: calendar)
        if schedule.resolveOverriddenDay(date: date, program: dataVM.trainingProgram) != nil {
            return false
        }
        state.busyDayKeys.insert(dayKey)
        if case .flex = PeriodizationEngine(calendar: calendar).resolvedTemplateDay(on: date, state: state) {
            return true
        }
        return false
    }
}
