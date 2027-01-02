import Foundation
import Observation

public enum WatchEditableField: Equatable, Sendable {
    case weight
    case reps
}

@Observable
@MainActor
public final class WatchSessionController {
    public var snapshot: WatchWorkoutSnapshot = .inactive
    public var lastAck: WatchCommandAck?
    public var isLogging = false
    public var isReachable = false
    public var pendingSyncCount = 0
    public var editableWeight: Double = 0
    public var editableReps: Int = 0
    /// Unit the Crown-edited (or snapshot-prefilled) `editableWeight` is expressed in.
    public var editableWeightUnit: WatchWeightUnit = .lb
    public var focusedField: WatchEditableField?
    public var logAckUIState: WatchLogAckUIState = .idle
    public var logConfirmationGeneration: UInt = 0
    public var logRejectionMessage: String?
    public var lastLoggedSetSummary: WatchLoggedSetSummary?
    public var restDismissed = false
    public var crownEditInProgress = false
    /// Rest end the user skipped or that hit 0:00. A later phone rest uses a new end time.
    private var dismissedRestEndsAt: Date?
    /// Unit in effect when the in-progress Crown edit started.
    private var crownEditWeightUnit: WatchWeightUnit?

    private var pendingLogSummaries: [UUID: WatchLoggedSetSummary] = [:]
    private var pendingLogSetIndices: [UUID: Int] = [:]
    private var rejectionDismissTask: Task<Void, Never>?
    private var ackTimeoutTask: Task<Void, Never>?

    private let transport: WatchTransport
    private let outbox: WatchCommandOutbox
    private var syncedSnapshotKey: String?

    public var displaySnapshot: WatchWorkoutSnapshot {
        snapshot
    }

    public var confirmedLogSummary: WatchLoggedSetSummary? {
        if case .confirmed(let summary) = logAckUIState {
            return summary
        }
        return nil
    }

    public var waitingForPhoneReason: String? {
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

    public init(
        transport: WatchTransport? = nil,
        outbox: WatchCommandOutbox? = nil
    ) {
        let resolvedTransport = transport ?? Self.defaultTransport()
        self.transport = resolvedTransport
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
        #if canImport(WatchConnectivity)
        if let wcTransport = resolvedTransport as? WCSessionWatchTransport {
            isReachable = wcTransport.isReachable
        } else {
            isReachable = resolvedTransport.isReachable
        }
        #else
        isReachable = resolvedTransport.isReachable
        #endif
        restoreAckUIFromOutbox()
        applyUITestDemoIfNeeded()
    }

    public static func forAppLaunch() -> WatchSessionController {
        if FitLogWatchUITestLaunch.usesDemoSnapshot {
            return WatchSessionController(transport: InMemoryWatchTransport(reachable: true))
        }
        return WatchSessionController()
    }

    private static func defaultTransport() -> WatchTransport {
        #if canImport(WatchConnectivity)
        return WCSessionWatchTransport()
        #else
        return InMemoryWatchTransport()
        #endif
    }

    public func start() {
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

    public func syncEditableFromSnapshotIfNeeded() {
        let snap = displaySnapshot
        let key = snapshotSyncKey(snap)
        guard key != syncedSnapshotKey else { return }
        applyPrefill(from: snap)
    }

    public func applyCrownDelta(_ delta: Double) {
        guard let field = focusedField else { return }
        crownEditInProgress = true
        crownEditWeightUnit = editableWeightUnit
        switch field {
        case .weight:
            editableWeight = WatchCrownMath.applyWeightDelta(
                editableWeight,
                delta: delta,
                unit: editableWeightUnit
            )
        case .reps:
            editableReps = WatchCrownMath.applyRepsDelta(editableReps, delta: delta)
        }
    }

    public func hasPendingCommandForCurrentSet() -> Bool {
        WatchSetLoggingUI.hasPendingCommand(
            for: displaySnapshot,
            in: outbox.pendingCommands()
        )
    }

    public func logCurrentSet() {
        let snap = displaySnapshot
        guard WatchSetLoggingUI.canLogSet(
            snapshot: snap,
            editableReps: editableReps,
            isLogging: isLogging,
            hasPendingCommandForCurrentSet: hasPendingCommandForCurrentSet()
        ) else { return }
        // Never log a Crown number under a different unit than the one it was edited in.
        guard editableWeightUnit == snap.weightUnit else {
            applyPrefill(from: snap)
            return
        }
        isLogging = true
        clearRejectionBanner()
        let summary = WatchLoggedSetSummary(
            weight: editableWeight,
            reps: editableReps,
            weightUnit: editableWeightUnit
        )
        let command = WatchLogSetCommand.fromWatchSession(
            snapshot: snap,
            weight: editableWeight,
            reps: editableReps,
            weightUnit: editableWeightUnit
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
        ingestAck(
            WatchCommandAck(commandId: command.commandId, result: .applied),
            loggedSummary: summary
        )
    }

    public func dismissLogConfirmation() {
        logAckUIState = .idle
    }

    public func dismissRejectionBanner() {
        rejectionDismissTask?.cancel()
        logRejectionMessage = nil
    }

    public func refreshPendingCount() {
        pendingSyncCount = outbox.pendingCommands().count
    }

    /// Rest ending never synthesizes a set. The Watch shows the latest iPhone snapshot as-is.
    public func completeRestLocally() {
        let snap = displaySnapshot
        guard snap.isActive, snap.restEndsAt != nil else { return }
        restDismissed = true
        dismissedRestEndsAt = snap.restEndsAt
        _ = WatchRestCompletion.snapshotAfterRest(from: snap)
        transport.requestSnapshot()
    }

    /// When the phone rest clock hits 0, dismiss that rest end and ask for a fresh snapshot.
    public func completeRestIfElapsed(now: Date = Date()) {
        guard let endsAt = displaySnapshot.restEndsAt, endsAt <= now else { return }
        if restDismissed, dismissedRestEndsAt == endsAt { return }
        completeRestLocally()
    }

    public func restoreAckUIFromOutbox() {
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

    /// Applies an iPhone snapshot through the same path WatchConnectivity uses.
    public func ingestSnapshot(_ phoneSnapshot: WatchWorkoutSnapshot) {
        applyPhoneSnapshot(phoneSnapshot)
    }

    /// Applies a phone ack through the same path WatchConnectivity uses.
    public func ingestAck(_ ack: WatchCommandAck) {
        ingestAck(ack, loggedSummary: pendingSummary(for: ack))
    }

    /// Pending log commands currently queued on the Watch (unit tests and status UI).
    public func pendingLogCommands() -> [WatchLogSetCommand] {
        outbox.pendingCommands()
    }

    private func ingestAck(_ ack: WatchCommandAck, loggedSummary: WatchLoggedSetSummary?) {
        handleIncomingAck(ack, loggedSummary: loggedSummary)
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
            hasInProgressCrownEdits: crownEditInProgress,
            crownEditWeightUnit: crownEditWeightUnit ?? editableWeightUnit
        )
        snapshot = incoming
        // Skip applies only to the rest the Watch dismissed. Any newer phone rest
        // (new end time) shows the countdown again, even on the same exercise.
        if incoming.restEndsAt != dismissedRestEndsAt {
            restDismissed = false
            dismissedRestEndsAt = nil
        }
        if keepCrown {
            syncedSnapshotKey = snapshotSyncKey(incoming)
        } else {
            syncedSnapshotKey = nil
            syncEditableFromSnapshotIfNeeded()
        }
    }

    private func applyPrefill(from snap: WatchWorkoutSnapshot) {
        syncedSnapshotKey = snapshotSyncKey(snap)
        editableWeight = snap.prefillWeight
        editableReps = snap.prefillReps
        editableWeightUnit = snap.weightUnit
        focusedField = nil
        crownEditInProgress = false
        crownEditWeightUnit = nil
    }

    private func snapshotSyncKey(_ snap: WatchWorkoutSnapshot) -> String {
        "\(snap.workoutId)-\(snap.exerciseId)-\(snap.setIndex)-\(snap.prefillWeight)-\(snap.prefillReps)-\(snap.weightUnit.rawValue)"
    }

    private func bind() {
        transport.onReceiveSnapshot = { [weak self] snapshot in
            Task { @MainActor in
                self?.ingestSnapshot(snapshot)
            }
        }
        transport.onReceiveAck = { [weak self] ack in
            Task { @MainActor in
                self?.ingestAck(ack)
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
            editableWeightUnit = .lb
            logAckUIState = .confirmed(WatchLoggedSetSummary(weight: 190, reps: 8, weightUnit: .lb))
            logConfirmationGeneration = 1
            syncedSnapshotKey = nil
        case .currentSet:
            if FitLogWatchUITestLaunch.isExportingAppStoreScreenshots {
                snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillWeight: 190)
                syncedSnapshotKey = nil
                editableWeight = 190
                editableReps = 8
                editableWeightUnit = .lb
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
                reps: max(snapshot.prefillReps, 1),
                weightUnit: snapshot.weightUnit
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
