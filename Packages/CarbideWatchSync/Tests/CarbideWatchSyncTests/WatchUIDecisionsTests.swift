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
        #expect(WatchLogAckUI.statusMessage(for: .awaitingAckReachable) == "Sending…")
        #expect(WatchLogAckUI.statusMessage(for: .queuedOnWatch) == "Saved — syncs to iPhone")
        #expect(WatchLogAckUI.showsLogConfirmationScreen(for: .idle) == false)
        let summary = WatchLoggedSetSummary(weight: 190, reps: 8, weightUnit: .lb)
        #expect(WatchLogAckUI.showsLogConfirmationScreen(for: .confirmed(summary)) == true)
        #expect(summary.confirmationLine == "190 lb × 8")
    }

    @Test func watchNeverAdvancesSetIndexWhilePhoneIsResting() {
        let resting = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Overhead Press",
            setIndex: 5,
            totalSets: 5,
            prefillWeight: 185,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(45),
            isActive: true
        )
        let shown = WatchPhoneSnapshotPolicy.appliedSnapshot(incoming: resting)
        #expect(shown.setIndex == 5)
        #expect(shown.exerciseName == "Overhead Press")
        #expect(shown.prefillWeight == 185)
        #expect(WatchRestCompletion.snapshotAfterRest(from: shown).setIndex == 5)
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: shown,
                isReachable: true,
                pendingSyncCount: 0,
                logAckUIState: .idle,
                now: Date(),
                restDismissed: true
            ) == .activeSet(showsUnreachableBanner: false)
        )
        #expect(shown.setIndex == resting.setIndex)
    }

    @Test func restCompletion_showsPhoneSnapshotAsIs() {
        let resting = WatchWorkoutSnapshot(
            workoutId: UUID(),
            exerciseId: UUID(),
            exerciseName: "Incline Press",
            setIndex: 2,
            totalSets: 3,
            prefillWeight: 135,
            prefillReps: 10,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(45),
            isActive: true
        )
        let shown = WatchRestCompletion.snapshotAfterRest(from: resting)
        #expect(shown == resting)
        #expect(shown.setIndex == 2)
        #expect(shown.exerciseName == "Incline Press")
        #expect(shown.prefillWeight == 135)
        #expect(shown.prefillReps == 10)
    }

    @Test @MainActor func crossExerciseTransitionAfterRest_phoneSnapshotAlwaysWins() {
        let harness = WatchControllerHarness()
        let overheadId = UUID()
        let inclineId = UUID()
        let treadmillId = UUID()
        let workoutId = UUID()
        let afterOverheadLog = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: overheadId,
            exerciseName: "Overhead Press",
            setIndex: 4,
            totalSets: 4,
            prefillWeight: 185,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: Date().addingTimeInterval(-1),
            isActive: true
        )
        harness.controller.ingestSnapshot(afterOverheadLog)
        harness.controller.completeRestLocally()
        #expect(harness.controller.displaySnapshot.exerciseName == "Overhead Press")
        #expect(harness.controller.displaySnapshot.setIndex == 4)

        let incline = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: inclineId,
            exerciseName: "Incline Press",
            setIndex: 2,
            totalSets: 3,
            prefillWeight: 135,
            prefillReps: 10,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        harness.controller.ingestSnapshot(incline)
        #expect(harness.controller.displaySnapshot.exerciseId == inclineId)
        #expect(harness.controller.displaySnapshot.exerciseName == "Incline Press")
        #expect(harness.controller.displaySnapshot.setIndex == 2)
        #expect(harness.controller.editableWeight == 135)
        #expect(harness.controller.editableReps == 10)
        #expect(harness.controller.editableWeightUnit == .lb)
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: harness.controller.displaySnapshot,
                isReachable: harness.controller.isReachable,
                pendingSyncCount: harness.controller.pendingSyncCount,
                logAckUIState: harness.controller.logAckUIState,
                now: Date(),
                restDismissed: harness.controller.restDismissed
            ) == .activeSet(showsUnreachableBanner: false)
        )

        let treadmill = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: treadmillId,
            exerciseName: "Treadmill",
            setIndex: 0,
            totalSets: 0,
            prefillWeight: 0,
            prefillReps: 0,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        harness.controller.ingestSnapshot(treadmill)
        #expect(harness.controller.displaySnapshot.exerciseName == "Treadmill")
        #expect(WatchWorkoutScreenSelector.isCardioCompanionSnapshot(harness.controller.displaySnapshot))
        #expect(WatchSetLoggingUI.activeSetPresentation(for: harness.controller.displaySnapshot) == .cardioOnPhone)
        #expect(
            !WatchSetLoggingUI.canLogSet(
                snapshot: harness.controller.displaySnapshot,
                editableReps: harness.controller.editableReps,
                isLogging: harness.controller.isLogging
            )
        )
    }

    @Test @MainActor func phoneIndexBehindWatchLastLog_watchFollowsPhone() {
        let harness = WatchControllerHarness()
        let workoutId = UUID()
        let exerciseId = UUID()
        let setFour = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Incline Press",
            setIndex: 4,
            totalSets: 4,
            prefillWeight: 135,
            prefillReps: 10,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        harness.controller.ingestSnapshot(setFour)
        harness.controller.logCurrentSet()
        let logged = harness.controller.pendingLogCommands().first
        #expect(logged?.setIndex == 4)
        if let commandId = logged?.commandId {
            harness.controller.ingestAck(WatchCommandAck(commandId: commandId, result: .applied))
        }
        harness.controller.dismissLogConfirmation()

        let phoneBehind = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Incline Press",
            setIndex: 2,
            totalSets: 3,
            prefillWeight: 135,
            prefillReps: 10,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        harness.controller.ingestSnapshot(phoneBehind)
        #expect(harness.controller.displaySnapshot.setIndex == 2)
        #expect(harness.controller.displaySnapshot.setIndex < 4)
        #expect(harness.controller.editableWeight == 135)
        #expect(harness.controller.editableReps == 10)
        #expect(
            WatchSetLoggingUI.canLogSet(
                snapshot: harness.controller.displaySnapshot,
                editableReps: harness.controller.editableReps,
                isLogging: false
            )
        )
        #expect(
            WatchWorkoutScreenSelector.displayPhase(
                snapshot: harness.controller.displaySnapshot,
                isReachable: true,
                pendingSyncCount: harness.controller.pendingSyncCount,
                logAckUIState: harness.controller.logAckUIState,
                now: Date()
            ) == .activeSet(showsUnreachableBanner: false)
        )
    }

    @Test func relaunchWithPendingOutbox_rebuildsSavedOrSendingStatus() {
        #expect(WatchLogAckUI.restoredState(pendingCount: 1, isReachable: false) == .queuedOnWatch)
        #expect(WatchLogAckUI.restoredState(pendingCount: 1, isReachable: true) == .awaitingAckReachable)
        #expect(WatchLogAckUI.restoredState(pendingCount: 0, isReachable: true) == .idle)
        #expect(
            WatchSetLoggingUI.logSetDisabledReason(
                snapshot: WatchWorkoutSnapshot(
                    workoutId: UUID(),
                    exerciseId: UUID(),
                    exerciseName: "Bench",
                    setIndex: 1,
                    totalSets: 4,
                    prefillWeight: 185,
                    prefillReps: 8,
                    weightUnit: .lb,
                    restEndsAt: nil,
                    isActive: true
                ),
                editableReps: 8,
                isLogging: false,
                hasPendingCommandForCurrentSet: true,
                logAckUIState: .idle,
                isReachable: false
            ) == "Saved — syncs to iPhone"
        )
    }

    @Test func reachabilityAndTimeout_switchToSavedState() {
        #expect(WatchLogAckUI.afterEnqueue(isReachable: true) == .awaitingAckReachable)
        #expect(WatchLogAckUI.afterEnqueue(isReachable: false) == .queuedOnWatch)
        #expect(WatchLogAckUI.afterAckTimeout(current: .awaitingAckReachable) == .queuedOnWatch)
        #expect(
            WatchLogAckUI.afterReachabilityChange(
                current: .awaitingAckReachable,
                isReachable: false,
                pendingCount: 1
            ) == .queuedOnWatch
        )
        #expect(
            WatchLogAckUI.afterReachabilityChange(
                current: .queuedOnWatch,
                isReachable: true,
                pendingCount: 1
            ) == .awaitingAckReachable
        )
        #expect(WatchLogAckUI.statusMessage(for: .queuedOnWatch) == "Saved — syncs to iPhone")
    }

    @Test func wrongSetRejection_requestsSnapshotResync() {
        let ack = WatchCommandAck(commandId: UUID(), result: .rejected(reason: "unexpectedSetIndex"))
        #expect(WatchLogAckUI.shouldRequestSnapshotAfterRejection(ack))
        #expect(WatchCommandRejectionMessage.userMessage(for: "unexpectedSetIndex") == "Couldn't log: wrong set number")
        let applied = WatchCommandAck(commandId: UUID(), result: .applied)
        #expect(!WatchLogAckUI.shouldRequestSnapshotAfterRejection(applied))
    }

    @Test func crownEdits_keptOnlyForSameExerciseRowAndSet() {
        let workoutId = UUID()
        let exerciseId = UUID()
        let current = WatchWorkoutSnapshot(
            workoutId: workoutId,
            exerciseId: exerciseId,
            exerciseName: "Bench",
            setIndex: 2,
            totalSets: 4,
            prefillWeight: 185,
            prefillReps: 8,
            weightUnit: .lb,
            restEndsAt: nil,
            isActive: true
        )
        var sameSet = current
        sameSet.prefillWeight = 190
        #expect(
            WatchPhoneSnapshotPolicy.shouldKeepCrownEdits(
                current: current,
                incoming: sameSet,
                hasInProgressCrownEdits: true
            )
        )
        var nextSet = current
        nextSet.setIndex = 3
        #expect(
            !WatchPhoneSnapshotPolicy.shouldKeepCrownEdits(
                current: current,
                incoming: nextSet,
                hasInProgressCrownEdits: true
            )
        )
        var kgSameSet = current
        kgSameSet.weightUnit = .kg
        kgSameSet.prefillWeight = 84
        #expect(
            !WatchPhoneSnapshotPolicy.shouldKeepCrownEdits(
                current: current,
                incoming: kgSameSet,
                hasInProgressCrownEdits: true,
                crownEditWeightUnit: .lb
            )
        )
    }

    @Test @MainActor func crownEditLbThenKgSnapshot_discardsRawNumberAndLogsPrefillUnit() {
        let harness = WatchControllerHarness()
        let workoutId = UUID()
        let exerciseId = UUID()
        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 185,
                prefillReps: 8,
                weightUnit: .lb,
                restEndsAt: nil,
                isActive: true
            )
        )
        harness.controller.focusedField = .weight
        for _ in 0..<9 {
            harness.controller.applyCrownDelta(1)
        }
        #expect(harness.controller.editableWeight == 230)
        #expect(harness.controller.editableWeightUnit == .lb)

        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 84,
                prefillReps: 8,
                weightUnit: .kg,
                restEndsAt: nil,
                isActive: true
            )
        )
        #expect(harness.controller.editableWeight != 230)
        #expect(harness.controller.editableWeight == 84)
        #expect(harness.controller.editableWeightUnit == .kg)
        #expect(harness.controller.displaySnapshot.weightUnit == .kg)
        #expect(harness.controller.crownEditInProgress == false)

        harness.controller.logCurrentSet()
        let command = harness.controller.pendingLogCommands().first
        #expect(command?.weight == 84)
        #expect(command?.weightUnit == .kg)
        #expect(!(command?.weight == 230 && command?.weightUnit == .kg))
    }

    @Test @MainActor func crownEditSameUnit_keepsEditedWeight() {
        let harness = WatchControllerHarness()
        let workoutId = UUID()
        let exerciseId = UUID()
        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 185,
                prefillReps: 8,
                weightUnit: .lb,
                restEndsAt: nil,
                isActive: true
            )
        )
        harness.controller.focusedField = .weight
        for _ in 0..<9 {
            harness.controller.applyCrownDelta(1)
        }
        #expect(harness.controller.editableWeight == 230)

        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 190,
                prefillReps: 8,
                weightUnit: .lb,
                restEndsAt: nil,
                isActive: true
            )
        )
        #expect(harness.controller.editableWeight == 230)
        #expect(harness.controller.editableWeightUnit == .lb)
        #expect(harness.controller.crownEditInProgress)

        harness.controller.logCurrentSet()
        let command = harness.controller.pendingLogCommands().first
        #expect(command?.weight == 230)
        #expect(command?.weightUnit == .lb)
    }

    @Test @MainActor func crownEditKgThenLbSnapshot_discardsRawNumberAndLogsPrefillUnit() {
        let harness = WatchControllerHarness()
        let workoutId = UUID()
        let exerciseId = UUID()
        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 80,
                prefillReps: 8,
                weightUnit: .kg,
                restEndsAt: nil,
                isActive: true
            )
        )
        harness.controller.focusedField = .weight
        for _ in 0..<4 {
            harness.controller.applyCrownDelta(1)
        }
        #expect(harness.controller.editableWeight == 90)
        #expect(harness.controller.editableWeightUnit == .kg)

        harness.controller.ingestSnapshot(
            WatchWorkoutSnapshot(
                workoutId: workoutId,
                exerciseId: exerciseId,
                exerciseName: "Bench",
                setIndex: 1,
                totalSets: 4,
                prefillWeight: 185,
                prefillReps: 8,
                weightUnit: .lb,
                restEndsAt: nil,
                isActive: true
            )
        )
        #expect(harness.controller.editableWeight != 90)
        #expect(harness.controller.editableWeight == 185)
        #expect(harness.controller.editableWeightUnit == .lb)
        #expect(harness.controller.displaySnapshot.weightUnit == .lb)

        harness.controller.logCurrentSet()
        let command = harness.controller.pendingLogCommands().first
        #expect(command?.weight == 185)
        #expect(command?.weightUnit == .lb)
        #expect(!(command?.weight == 90 && command?.weightUnit == .lb))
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

@MainActor
private struct WatchControllerHarness {
    let directory: URL
    let controller: WatchSessionController

    init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "carbide-watch-controller-\(UUID().uuidString)",
            isDirectory: true
        )
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        controller = WatchSessionController(
            transport: InMemoryWatchTransport(reachable: true),
            outbox: WatchCommandOutbox(directory: directory)
        )
        controller.isReachable = true
    }
}