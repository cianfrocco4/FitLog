//
//  InteractionHapticPolicyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct InteractionHapticPolicyTests {
    @Test func styles_stayRestrainedForCoreMoments() {
        #expect(InteractionHapticPolicy.style(for: .onboardingSelection) == .selection)
        #expect(InteractionHapticPolicy.style(for: .templateReordered) == .selection)
        #expect(InteractionHapticPolicy.style(for: .chartScrubSelection) == .selection)
        #expect(InteractionHapticPolicy.style(for: .onboardingStepCompleted) == .success)
        #expect(InteractionHapticPolicy.style(for: .templateSaved) == .success)
        #expect(InteractionHapticPolicy.style(for: .setLogged) == .success)
        #expect(InteractionHapticPolicy.style(for: .planWorkoutRescheduled) == .success)
    }

    @Test func restTimerHapticsOnly_doesNotMuteInteractionHaptics() {
        #expect(InteractionHapticPolicy.shouldPlayInteractionHaptic(restTimerHapticsOnly: true))
        #expect(InteractionHapticPolicy.shouldPlayInteractionHaptic(restTimerHapticsOnly: false))
    }

    @Test func setLogged_confirmsOnceForAnAcceptedSave() {
        #expect(InteractionHapticPolicy.shouldConfirmSetLogged(canSave: true, isSaving: false))
        #expect(!InteractionHapticPolicy.shouldConfirmSetLogged(canSave: false, isSaving: false))
        #expect(!InteractionHapticPolicy.shouldConfirmSetLogged(canSave: true, isSaving: true))
        #expect(!InteractionHapticPolicy.shouldConfirmSetLogged(canSave: false, isSaving: true))
    }

    @Test func templateSaveAndReorder_requireARealChange() {
        #expect(InteractionHapticPolicy.shouldConfirmTemplateSave(didPersistChange: true))
        #expect(!InteractionHapticPolicy.shouldConfirmTemplateSave(didPersistChange: false))
        #expect(InteractionHapticPolicy.shouldConfirmTemplateReorder(didReorder: true))
        #expect(!InteractionHapticPolicy.shouldConfirmTemplateReorder(didReorder: false))
        #expect(InteractionHapticPolicy.shouldConfirmPlanReschedule(didMove: true))
        #expect(!InteractionHapticPolicy.shouldConfirmPlanReschedule(didMove: false))
    }

    @Test func chartScrub_firesOnlyWhenSnappedIndexChanges() {
        #expect(InteractionHapticPolicy.shouldConfirmChartScrubSelection(previousIndex: nil, newIndex: 0))
        #expect(InteractionHapticPolicy.shouldConfirmChartScrubSelection(previousIndex: 0, newIndex: 1))
        #expect(!InteractionHapticPolicy.shouldConfirmChartScrubSelection(previousIndex: 1, newIndex: 1))
        #expect(!InteractionHapticPolicy.shouldConfirmChartScrubSelection(previousIndex: 1, newIndex: nil))
        #expect(!InteractionHapticPolicy.shouldConfirmChartScrubSelection(previousIndex: nil, newIndex: nil))
    }
}
