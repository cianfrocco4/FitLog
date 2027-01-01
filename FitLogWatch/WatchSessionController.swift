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
    var showingLogConfirmation = false
    /// Shown on the set screen when the iPhone rejects a queued log command.
    var logRejectionMessage: String?

    private let transport: WatchTransport
    private let outbox: WatchCommandOutbox
    private var syncedSnapshotKey: String?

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
        refreshPendingCount()
        if let wcTransport = transport as? WCSessionWatchTransport {
            isReachable = wcTransport.isReachable
        }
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
        refreshPendingCount()
        Task {
            try? await outbox.replay(using: transport)
        }
    }

    func syncEditableFromSnapshotIfNeeded() {
        let key = "\(snapshot.workoutId)-\(snapshot.exerciseId)-\(snapshot.setIndex)-\(snapshot.prefillWeight)-\(snapshot.prefillReps)"
        guard key != syncedSnapshotKey else { return }
        syncedSnapshotKey = key
        editableWeight = snapshot.prefillWeight
        editableReps = snapshot.prefillReps
        focusedField = nil
    }

    func applyCrownDelta(_ delta: Double) {
        guard let field = focusedField else { return }
        switch field {
        case .weight:
            editableWeight = WatchCrownMath.applyWeightDelta(
                editableWeight,
                delta: delta,
                unit: snapshot.weightUnit
            )
        case .reps:
            editableReps = WatchCrownMath.applyRepsDelta(editableReps, delta: delta)
        }
    }

    func logCurrentSet() {
        guard WatchSetLoggingUI.canLogSet(
            snapshot: snapshot,
            editableReps: editableReps,
            isLogging: isLogging
        ) else { return }
        isLogging = true
        logRejectionMessage = nil
        let command = WatchLogSetCommand.fromWatchSession(
            snapshot: snapshot,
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
        Task {
            try? await transport.sendCommand(command)
            refreshPendingCount()
            isLogging = false
            showingLogConfirmation = true
        }
    }

    func dismissLogConfirmation() {
        showingLogConfirmation = false
    }

    func refreshPendingCount() {
        pendingSyncCount = outbox.pendingCommands().count
    }

    private func bind() {
        transport.onReceiveSnapshot = { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                if snapshot.isActive, self.showingLogConfirmation {
                    let advanced = snapshot.setIndex > self.snapshot.setIndex
                        || snapshot.exerciseId != self.snapshot.exerciseId
                    if advanced || snapshot.restEndsAt != nil {
                        self.showingLogConfirmation = false
                    }
                }
                self.snapshot = snapshot
                self.syncEditableFromSnapshotIfNeeded()
            }
        }
        transport.onReceiveAck = { [weak self] ack in
            Task { @MainActor in
                self?.lastAck = ack
                switch ack.result {
                case .rejected(let reason):
                    self?.logRejectionMessage = WatchCommandRejectionMessage.userMessage(for: reason)
                    if self?.showingLogConfirmation == true {
                        self?.showingLogConfirmation = false
                    }
                case .applied, .duplicate:
                    self?.logRejectionMessage = nil
                }
                try? self?.outbox.acknowledge(ack)
                self?.refreshPendingCount()
            }
        }
        transport.onReachabilityChange = { [weak self] reachable in
            Task { @MainActor in
                self?.isReachable = reachable
                guard reachable else { return }
                try? await self?.outbox.replay(using: self?.transport ?? InMemoryWatchTransport())
                self?.refreshPendingCount()
            }
        }
    }

    private func applyUITestDemoIfNeeded() {
        guard FitLogWatchUITestLaunch.usesDemoSnapshot else { return }
        isReachable = true
        switch FitLogWatchUITestLaunch.screenshotPhase {
        case .rest:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(
                restEndsAt: Date().addingTimeInterval(75)
            )
        case .confirmation:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot(prefillWeight: 190, prefillReps: 8)
            editableWeight = 190
            editableReps = 8
            showingLogConfirmation = true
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
            logRejectionMessage = WatchCommandRejectionMessage.userMessage(for: "invalidReps")
        case .none:
            snapshot = WatchUITestDemoFixture.benchPressSnapshot()
            syncEditableFromSnapshotIfNeeded()
        }
        if FitLogWatchUITestLaunch.screenshotPhase == .confirmation {
            return
        }
        if FitLogWatchUITestLaunch.screenshotPhase == .rest {
            syncEditableFromSnapshotIfNeeded()
        }
    }

    nonisolated private static func storeDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("CarbideWatchSync", isDirectory: true)
    }
}