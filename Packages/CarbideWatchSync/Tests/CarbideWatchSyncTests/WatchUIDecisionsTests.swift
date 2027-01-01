import Foundation
import Testing
@testable import CarbideWatchSync

@Suite struct WatchUIDecisionsTests {
    @Test func crown_weight_lb_stepsByFiveAndClampsAtZero() {
        #expect(WatchCrownMath.applyWeightDelta(0, delta: 1, unit: .lb) == 5)
        #expect(WatchCrownMath.applyWeightDelta(135, delta: -1, unit: .lb) == 130)
        #expect(WatchCrownMath.applyWeightDelta(2, delta: -10, unit: .lb) == 0)
    }

    @Test func crown_weight_kg_stepsByTwoPointFive() {
        #expect(WatchCrownMath.weightStep(for: .kg) == 2.5)
        #expect(WatchCrownMath.applyWeightDelta(0, delta: 1, unit: .kg) == 2.5)
        #expect(WatchCrownMath.applyWeightDelta(10, delta: -1, unit: .kg) == 7.5)
    }

    @Test func crown_reps_stepsByOneAndClamps() {
        #expect(WatchCrownMath.applyRepsDelta(8, delta: 1) == 9)
        #expect(WatchCrownMath.applyRepsDelta(1, delta: -2) == 0)
    }

    @Test func restCountdown_formatsMinutesAndSeconds() {
        #expect(WatchRestCountdownFormat.label(secondsRemaining: 0) == "0:00")
        #expect(WatchRestCountdownFormat.label(secondsRemaining: 65) == "1:05")
        #expect(WatchRestCountdownFormat.label(secondsRemaining: -3) == "0:00")
    }

    @Test func hapticPolicy_firesOnceEach() {
        var policy = WatchRestHapticPolicy()
        #expect(policy.events(whenSecondsRemaining: 10).isEmpty)
        #expect(policy.events(whenSecondsRemaining: 3) == [.warningAtThreeSeconds])
        #expect(policy.events(whenSecondsRemaining: 2).isEmpty)
        #expect(policy.events(whenSecondsRemaining: 0) == [.completedAtZero])
        #expect(policy.events(whenSecondsRemaining: 0).isEmpty)
    }

    @Test func setLogging_cardioSnapshot_showsPhoneMessage() {
        let cardio = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Treadmill",
            setIndex: 0,
            totalSets: 0,
            prefillWeight: 0,
            prefillReps: 0,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        #expect(WatchWorkoutScreenSelector.isCardioCompanionSnapshot(cardio))
        #expect(WatchSetLoggingUI.activeSetPresentation(for: cardio) == .cardioOnPhone)
        #expect(
            WatchSetLoggingUI.logSetDisabledReason(snapshot: cardio, editableReps: 0, isLogging: false) == nil
        )
        #expect(!WatchSetLoggingUI.canLogSet(snapshot: cardio, editableReps: 8, isLogging: false))
    }

    @Test func setLogging_zeroReps_blocksWithReason_allowsAtZeroWeight() {
        let strength = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Pull-Up",
            setIndex: 1,
            totalSets: 3,
            prefillWeight: 0,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        #expect(WatchSetLoggingUI.canLogSet(snapshot: strength, editableReps: 8, isLogging: false))
        #expect(WatchSetLoggingUI.canLogSet(snapshot: strength, editableReps: 0, isLogging: false) == false)
        #expect(
            WatchSetLoggingUI.logSetDisabledReason(snapshot: strength, editableReps: 0, isLogging: false)
                == "Turn the Crown to set reps"
        )
        #expect(WatchSetLoggingUI.canLogSet(snapshot: strength, editableReps: 5, isLogging: false))
        #expect(
            WatchSetLoggingUI.logSetDisabledReason(snapshot: strength, editableReps: 5, isLogging: false) == nil
        )
    }

    @Test func rejectionMessages_mapKnownReasons() {
        #expect(WatchCommandRejectionMessage.userMessage(for: "invalidReps") == "Couldn't log: reps must be at least 1")
        #expect(WatchCommandRejectionMessage.userMessage(for: "unsupportedVersion") == "Couldn't log: update Carbide on iPhone")
        #expect(WatchCommandRejectionMessage.userMessage(for: "undecodable") == "Couldn't log: command unreadable")
        #expect(WatchCommandRejectionMessage.userMessage(for: "missingWeightUnit") == "Couldn't log: missing weight unit")
    }

    @Test func displayPhase_prefersConfirmationThenRestThenUnreachable() {
        let active = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Bench",
            setIndex: 1,
            totalSets: 4,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(60),
            isActive: true
        )
        let now = Date()
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: active,
                isReachable: false,
                pendingSyncCount: 2,
                logAckUIState: .confirmed(WatchLoggedSetSummary(weight: 135, reps: 8, weightUnit: .lb)),
                now: now
            ) == .logConfirmation
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: active,
                isReachable: false,
                pendingSyncCount: 2,
                logAckUIState: .idle,
                now: now
            ) == .restCountdown(showsUnreachableBanner: true)
        )
        let noRest = WatchWorkoutSnapshot(
            workoutId: active.workoutId,
            exerciseId: active.exerciseId,
            exerciseName: active.exerciseName,
            setIndex: active.setIndex,
            totalSets: active.totalSets,
            prefillWeight: active.prefillWeight,
            prefillReps: active.prefillReps,
            weightUnit: active.weightUnit,
            restEndsAt: nil,
            isActive: true
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: noRest,
                isReachable: false,
                pendingSyncCount: 1,
                logAckUIState: .idle,
                now: now
            ) == .activeSet(showsUnreachableBanner: true)
        )
        #expect(
            WatchWorkoutScreenSelector.idleUnreachablePendingCount(
                snapshot: noRest,
                isReachable: false,
                pendingSyncCount: 2
            ) == 2
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: .inactive,
                isReachable: true,
                pendingSyncCount: 0,
                logAckUIState: .idle,
                now: now
            ) == .idleNoWorkout
        )
    }

    @Test func logAckUI_messagesAndConfirmationGate() {
        #expect(WatchLogAckUI.statusMessage(for: .awaitingAckReachable) == "Sending to iPhone…")
        #expect(WatchLogAckUI.statusMessage(for: .queuedOnWatch) == "Saved on Watch — will sync to iPhone")
        #expect(WatchLogAckUI.showsLogConfirmationScreen(for: .idle) == false)
        let summary = WatchLoggedSetSummary(weight: 190, reps: 8, weightUnit: .lb)
        #expect(WatchLogAckUI.showsLogConfirmationScreen(for: .confirmed(summary)) == true)
        #expect(summary.confirmationLine == "190 lb × 8")
    }

    @Test func restAdvance_afterLoggedSet_clearsRestAndPrefills() {
        let resting = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Bench",
            setIndex: 2,
            totalSets: 4,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(45),
            isActive: true
        )
        let advanced = WatchRestAdvance.snapshotAfterRest(
            from: resting,
            lastLoggedSetIndex: 1,
            lastLoggedWeight: 190,
            lastLoggedReps: 8
        )
        #expect(advanced.restEndsAt == nil)
        #expect(advanced.setIndex == 2)
        #expect(advanced.prefillWeight == 190)
        #expect(advanced.prefillReps == 8)
    }

    @Test func pendingCommand_blocksDuplicateLogForSameSet() {
        let snapshot = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Bench",
            setIndex: 1,
            totalSets: 4,
            prefillWeight: 135,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        let command = WatchLogSetCommand(
            workoutId: snapshot.workoutId,
            exerciseId: snapshot.exerciseId,
            setIndex: 1,
            weight: 135,
            weightUnit: .lb,
            reps: 8
        )
        #expect(WatchSetLoggingUI.hasPendingCommand(for: snapshot, in: [command]))
        #expect(
            WatchSetLoggingUI.canLogSet(
                snapshot: snapshot,
                editableReps: 8,
                isLogging: false,
                hasPendingCommandForCurrentSet: true
            ) == false
        )
    }
}