//
//  InteractionHapticPolicy.swift
//  FitLog
//
//  Maps core interaction moments to restrained haptic styles. Views play these
//  through SwiftUI `.sensoryFeedback`, which follows the system haptics setting.
//  Rest-timer haptics-only mutes rest-complete sound; it does not mute UI haptics.
//

import Foundation

enum InteractionHapticMoment: String, Equatable, Sendable, CaseIterable {
    case onboardingStepCompleted
    case onboardingSelection
    case templateSaved
    case templateReordered
    case setLogged
    case planWorkoutRescheduled
    case chartScrubSelection
}

enum InteractionHapticStyle: String, Equatable, Sendable {
    case selection
    case success
    case lightImpact
}

enum InteractionHapticPolicy {
    /// Rest-timer haptics-only is an alert-sound preference, not a global mute.
    static func shouldPlayInteractionHaptic(restTimerHapticsOnly _: Bool) -> Bool {
        true
    }

    static func style(for moment: InteractionHapticMoment) -> InteractionHapticStyle {
        switch moment {
        case .onboardingSelection, .templateReordered, .chartScrubSelection:
            return .selection
        case .onboardingStepCompleted, .templateSaved, .setLogged, .planWorkoutRescheduled:
            return .success
        }
    }

    /// One set-logged confirmation per accepted save. Blocked or in-flight saves stay silent.
    static func shouldConfirmSetLogged(canSave: Bool, isSaving: Bool) -> Bool {
        canSave && !isSaving
    }

    static func shouldConfirmTemplateSave(didPersistChange: Bool) -> Bool {
        didPersistChange
    }

    static func shouldConfirmTemplateReorder(didReorder: Bool) -> Bool {
        didReorder
    }

    static func shouldConfirmPlanReschedule(didMove: Bool) -> Bool {
        didMove
    }

    static func shouldConfirmChartScrubSelection(previousIndex: Int?, newIndex: Int?) -> Bool {
        HistoryChartScrubSelection.shouldFireSelectionHaptic(
            previousIndex: previousIndex,
            newIndex: newIndex
        )
    }
}
