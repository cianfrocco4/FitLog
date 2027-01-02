import CarbideWatchSync
import Foundation
import Observation

enum WatchEditableField: Equatable {
    case weight
    case reps
}

@Observable
@MainActor
final class WatchSessionController {
    var snapshot: WatchWorkoutSnapshot = .inactive
    var lastAck: WatchCommandAck?
    var isLogging = false
    var isReachable = false
    var pendingSyncCount = 0
    var editableWeight: Double = 0
    var editableReps: Int = 0
    var focusedField: WatchEditableField?
    var logAckUIState: WatchLogAckUIState = .idle
    var logConfirmationGeneration: UInt = 0
    var logRejectionMessage: String?
    var lastLoggedSetSummary: WatchLoggedSetSummary?
    var restDismissed = false
    var crownEditInProgress = false
    /// Rest end the user skipped or that hit 0:00. A later phone rest uses a new end time.
    private var dismissedRestEndsAt: Date?

    private var pendingLogSummaries: [UUID: WatchLoggedSetSummary] = [:]
    private var pendingLogSetIndices: [UUID: Int] = [:]
    private var rejectionDismissTask: Task<Void, Never>?
    private var ackTimeoutTask: Task<Void, Never>?

    private let transport: WatchTransport
    private let outbox: WatchCommandOutbox
    private var syncedSnapshotKey: String?

    var displaySnapshot: WatchWorkoutSnapshot {
        snapshot
    }

    var confirmedLogSummary: WatchLoggedSetSummary? {
        if case .confirmed(let summary) = logAckUIState {
            return summary
        }
        return nil
    }

    var waitingForPhoneReason: String? {
        if case .waitingForPhone(let reason) = WatchWorkoutScreenSelector.displayPhase(
            snapshot: displaySnapshot,
            isReachable: isReachable,
            pendingSyncCount: pendingSyncCount,
            logAckUIState: logAckUIState,
            now: Date(),
            restDismissed: restDismissed
        ) {
            return reason
        }
        if !isReachable, restDismissed || (displaySnapshot.restEndsAt.map { $0 <= Date() } ?? false) {
            return WatchRestCompletion.waitingReason(isReachable: false)
        }
        return nil
    }

    init(
        transport: WatchTransport = WCSessionWatchTransport(),
        outbox: WatchCommandOutbox? = nil
    ) {
        self.transport = transport
        if FitLogWatchUITestLaunch.usesDemoSnapshot {
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
                "carbide-watch-uitest-\(UUID().uuidString)",
                isDirectory: true
            )
            self.outbox = outbox ?? WatchCommandOutbox(directory: temp)
        } else {
            self.outbox = outbox ?? WatchCommandOutbox(directory: Self.storeDirectory())
        }
        bind()
        if let wcTransport = transport as? WCSessionWatchTransport {
            isReachable = wcTransport.isReachable
        } else {
            isReachable = transport.isReachable
        }
        restoreAckUIFromOutbox()
        applyUITestDemoIfNeeded()
    }

    static func forAppLaunch() -> WatchSessionController {
        if FitLogWatchUITestLaunch.usesDemoSnapshot {
            return WatchSessionController(transport: InMemoryWatchTransport(reachable: true))
        }
        return WatchSessionController()
    }

    func start() {
        transport.activate()
        transport.requestSnapshot()
        restoreAckUIFromOutbox()
        Task {
            try? await outbox.replay(using: transport)
            refreshPendingCount()
            restoreAckUIFromOutbox()
        }
        if pendingSyncCount > 0 {
            scheduleAckTimeoutIfNeeded()
        }
    }

    func syncEditableFromSnapshotIfNeeded() {
        let snap = displaySnapshot
        let key = "\(snap.workoutId)-\(snap.exerciseId)-\(snap.setIndex)-\(snap.prefillWeight)-\(snap.prefillReps)"
        guard key != syncedSnapshotKey else { return }
        syncedSnapshotKey = key
        editableWeight = snap.prefillWeight
        editableReps = snap.prefillReps
        focusedField = nil
        crownEditInProgress = false
    }

    func applyCrownDelta(_ delta: Double) {
        guard let field = focusedField else { return }
        crownEditInProgress = true
        switch field {
        case .weight:
            editableWeight = WatchCrownMath.applyWeightDelta(
                editableWeight,
                delta: delta,
                unit: displaySnapshot.weightUnit
            )
        case .reps:
            editableReps = WatchCrownMath.applyRepsDelta(editableReps, delta: delta)
        }
    }

    func hasPendingCommandForCurrentSet() -> Bool {
        WatchSetLoggingUI.hasPendingCommand(
            for: displaySnapshot,
            in: outbox.pendingCommands()
        )
    }

    func logCurrentSet() {
        let snap = displaySnapshot
        guard WatchSetLoggingUI.canLogSet(
            snapshot: snap,
            editableReps: editableReps,
            isLogging: isLogging,
            hasPendingCommandForCurrentSet: hasPendingCommandForCurrentSet()
        ) else { return }
        isLogging = true
        clearRejectionBanner()
        let summary = WatchLoggedSetSummary(
            weight: editableWeight,
            reps: editableReps,
            weightUnit: snap.weightUnit
        )
        let command = WatchLogSetCommand.fromWatchSession(
            snapshot: snap,
            weight: editableWeight,
            reps: editableReps
        )
        do {
            try outbox.enqueue(command)
            refreshPendingCount()
        } catch {
            isLogging = false
            return
        }
        pendingLogSummaries[command.commandId] = summary
        pendingLogSetIndices[command.commandId] = command.setIndex
        logAckUIState = WatchLogAckUI.afterEnqueue(isReachable: isReachable)
        scheduleAckTimeoutIfNeeded()
        Task {
            try? await transport.sendCommand(command)
            refreshPendingCount()
            isLogging = false
            if !isReachable {
                logAckUIState = .queuedOnWatch
            }
            simulateUITestAckIfNeeded(for: command, summary: summary)
        }
    }

    private func simulateUITestAckIfNeeded(for command: WatchLogSetCommand, summary: WatchLoggedSetSummary) {
        guard FitLogWatchUITestLaunch.simulatesImmediateLogAck else { return }
        handleIncomingAck(
            WatchCommandAck(commandId: command.commandId, result: .applied),
            loggedSummary: summary
        )
    }

    func dismissLogConfirmation() {
        logAckUIState = .idle
    }

    func dismissRejectionBanner() {
        rejectionDismissTask?.cancel()
        logRejectionMessage = nil
    }

    func refreshPendingCount() {
        pendingSyncCount = outbox.pendingCommands().count
    }

    /// Rest ending never synthesizes a set. The Watch shows the latest iPhone snapshot as-is.
    func completeRestLocally() {
        let snap = displaySnapshot
        guard snap.isActive, snap.restEndsAt != nil else { return }
        restDismissed = true
        dismissedRestEndsAt = snap.restEndsAt
        _ = WatchRestCompletion.snapshotAfterRest(from: snap)
        transport.requestSnapshot()
    }

    /// When the phone rest clock hits 0, dismiss that rest end and ask for a fresh snapshot.
    func completeRestIfElapsed(now: Date = Date()) {
        guard let endsAt = displaySnapshot.restEndsAt, endsAt <= now else { return }
        if restDismissed, dismissedRestEndsAt == endsAt { return }
        completeRestLocally()
    }

    func restoreAckUIFromOutbox() {
        refreshPendingCount()
        guard !WatchLogAckUI.showsLogConfirmationScreen(for: logAckUIState) else { return }
        if pendingSyncCount > 0 {
            logAckUIState = WatchLogAckUI.restoredState(
                pendingCount: pendingSyncCount,
                isReachable: isReachable
            )
        } else if case .awaitingAckReachable = logAckUIState {
            logAckUIState = .idle
        } else if case .queuedOnWatch = logAckUIState {
            logAckUIState = .idle
        }
    }

    private func handleIncomingAck(_ ack: WatchCommandAck, loggedSummary: WatchLoggedSetSummary?) {
        lastAck = ack
        ackTimeoutTask?.cancel()
        ackTimeoutTask = nil
        let summary = loggedSummary
            ?? pendingLogSummaries.removeValue(forKey: ack.commandId)
            ?? lastLoggedSetSummary
        switch ack.result {
        case .rejected(let reason):
            logAckUIState = .idle
            pendingLogSummaries.removeValue(forKey: ack.commandId)
            pendingLogSetIndices.removeValue(forKey: ack.commandId)
            showRejection(WatchCommandRejectionMessage.userMessage(for: reason))
            if WatchLogAckUI.shouldRequestSnapshotAfterRejection(ack) {
                transport.requestSnapshot()
            }
        case .applied, .duplicate:
            if let summary {
                lastLoggedSetSummary = summary
                pendingLogSetIndices.removeValue(forKey: ack.commandId)
                logAckUIState = .confirmed(summary)
                logConfirmationGeneration &+= 1
                clearRejectionBanner()
            }
        }
        try? outbox.acknowledge(ack)
        refreshPendingCount()
        if pendingSyncCount == 0, !WatchLogAckUI.showsLogConfirmationScreen(for: logAckUIState) {
            logAckUIState = .idle
        }
    }

    private func showRejection(_ message: String) {
        logRejectionMessage = message
        rejectionDismissTask?.cancel()
        rejectionDismissTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            logRejectionMessage = nil
        }
    }

    private func clearRejectionBanner() {
        rejectionDismissTask?.cancel()
        logRejectionMessage = nil
    }

    private func applyPhoneSnapshot(_ phoneSnapshot: WatchWorkoutSnapshot) {
        let incoming = WatchPhoneSnapshotPolicy.appliedSnapshot(incoming: phoneSnapshot)
        let keepCrown = WatchPhoneSnapshotPolicy.shouldKeepCrownEdits(
            current: snapshot,
            incoming: incoming,
            hasInProgressCrownEdits: crownEditInProgress
        )
        snapshot = incoming
        // Skip applies only to the rest the Watch dismissed. Any newer phone rest
        // (new end time) shows the countdown again, even on the same exercise.
        if incoming.restEndsAt != dismissedRestEndsAt {
            restDismissed = false
            dismissedRestEndsAt = nil
        }
        if keepCrown {
            syncedSnapshotKey = "\(incoming.workoutId)-\(incoming.exerciseId)-\(incoming.setIndex)-\(incoming.prefillWeight)-\(incoming.prefillReps)"
        } else {
            syncedSnapshotKey = nil
            syncEditableFromSnapshotIfNeeded()
        }
    }

    private func bind() {
        transport.onReceiveSnapshot = { [weak self] snapshot in
            Task { @MainActor in
                self?.applyPhoneSnapshot(snapshot)
            }
        }
        transport.onReceiveAck = { [weak self] ack in
            Task { @MainActor in
                self?.handleIncomingAck(ack, loggedSummary: self?.pendingSummary(for: ack))
            }
        }
        transport.onReachabilityChange = { [weak self] reachable in
            Task { @MainActor in
                guard let self else { return }
                self.isReachable = reachable
                self.refreshPendingCount()
                self.logAckUIState = WatchLogAckUI.afterReachabilityChange(
                    current: self.logAckUIState,
                    isReachable: reachable,
                    pendingCount: self.pendingSyncCount
                )
                if reachable {
                    try? await self.outbox.replay(using: self.transport)
                    self.transport.requestSnapshot()
                    self.refreshPendingCount()
                    self.scheduleAckTimeoutIfNeeded()
                } else if self.pendingSyncCount > 0 {
                    self.logAckUIState = .queuedOnWatch
                }
            }
        }
    }

    private func scheduleAckTimeoutIfNeeded() {
        guard case .awaitingAckReachable = logAckUIState else { return }
        if ackTimeoutTask != nil { return }
        ackTimeoutTask = Task {
            try? await Task.sleep(for: .seconds(WatchLogAckUI.ackTimeoutSeconds))
            ackTimeoutTask = nil
            guard !Task.isCancelled else { return }
            if case .awaitingAckReachable = logAckUIState, pendingSyncCount > 0 {
                logAckUIState = WatchLogAckUI.afterAckTimeout(current: logAckUIState)
            }
        }
    }

    private func pendingSummary(for ack: WatchCommandAck) -> WatchLoggedSetSummary? {
        if let pending = outbox.pendingCommands().first(where: { $0.commandId == ack.commandId }) {
            return WatchLoggedSetSummary(
                weight: pending.weight,
                reps: pending.reps,
                weightUnit: pending.weightUnit
            )
        }
        return lastLoggedSetSummary
    }

    private func applyUITestDemoIfNeeded() {
        guard FitLogWatchUITestLaunch.usesDemoSnapshot else { return }
        isReachable = !FitLogWatchUITestLaunch.simulatesOfflineLog
        switch FitLogWatchUITestLaunch.screenshotPhase {
        case .rest, .restSkip, .restRejection:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(
                restEndsAt: FitLogWatchUITestLaunch.screenshotPhase == .restSkip
                    ? Date().addingTimeInterval(3)
                    : Date().addingTimeInterval(75)
            )
            lastLoggedSetSummary = WatchLoggedSetSummary(weight: 190, reps: 8, weightUnit: .lb)
            if FitLogWatchUITestLaunch.screenshotPhase == .restRejection {
                showRejection(WatchCommandRejectionMessage.userMessage(for: "invalidReps"))
            }
        case .confirmation:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillWeight: 190, prefillReps: 8)
            editableWeight = 190
            editableReps = 8
            logAckUIState = .confirmed(WatchLoggedSetSummary(weight: 190, reps: 8, weightUnit: .lb))
            logConfirmationGeneration = 1
            syncedSnapshotKey = nil
        case .currentSet:
            if FitLogWatchUITestLaunch.isExportingAppStoreScreenshots {
                snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillWeight: 190)
                syncedSnapshotKey = nil
                editableWeight = 190
                editableReps = 8
                focusedField = .weight
            } else {
                snapshot = WatchUITestDemoFixture.benchPressSnapshot()
                syncEditableFromSnapshotIfNeeded()
            }
        case .zeroReps:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillReps: 8)
            syncEditableFromSnapshotIfNeeded()
            editableReps = 0
            focusedField = .reps
        case .cardio:
            snapshot = WatchUITestDemoFixture.cardioSnapshot()
            syncedSnapshotKey = "cardio"
        case .rejection:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot()
            syncEditableFromSnapshotIfNeeded()
            showRejection(WatchCommandRejectionMessage.userMessage(for: "invalidReps"))
        case .offlineQueued:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot()
            syncEditableFromSnapshotIfNeeded()
            isReachable = false
            if let transport = transport as? InMemoryWatchTransport {
                transport.setReachable(false)
            }
            let queued = WatchLogSetCommand.fromWatchSession(
                snapshot: snapshot,
                weight: snapshot.prefillWeight,
                reps: max(snapshot.prefillReps, 1)
            )
            try? outbox.enqueue(queued)
            restoreAckUIFromOutbox()
        case .none:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillReps: 8)
            syncEditableFromSnapshotIfNeeded()
        }
        if FitLogWatchUITestLaunch.screenshotPhase == .confirmation {
            return
        }
        if FitLogWatchUITestLaunch.screenshotPhase == .rest
            || FitLogWatchUITestLaunch.screenshotPhase == .restSkip
            || FitLogWatchUITestLaunch.screenshotPhase == .restRejection {
            syncEditableFromSnapshotIfNeeded()
        }
    }

    nonisolated private static func storeDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("CarbideWatchSync", isDirectory: true)
    }
}
