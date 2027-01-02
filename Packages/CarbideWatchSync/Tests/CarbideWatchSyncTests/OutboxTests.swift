import Foundation
import Testing
@testable import CarbideWatchSync

@Suite
struct OutboxTests {
    @Test func inMemoryTransport_invokesReplyAfterHandlerFinishes() async throws {
        let pair = InMemoryWatchTransport.makePair(reachable: true)
        var replied = false
        pair.phone.onReceiveCommand = { _, reply in
            replied = true
            reply()
        }

        let command = WatchLogSetCommand(
            workoutId: UUID(),
            exerciseId: UUID(),
            setIndex: 1,
            weight: 100,
            weightUnit: .lb,
            reps: 5
        )
        try await pair.watch.sendCommand(command)
        #expect(replied)
    }
    @Test func offlineThenReconnect_replaysOnceAndClearsAfterAck() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let pair = InMemoryWatchTransport.makePair(reachable: false)
        let outbox = WatchCommandOutbox(directory: directory)
        let ledger = AppliedCommandLedger(directory: directory.appendingPathComponent("ledger", isDirectory: true))
        var applied: [WatchLogSetCommand] = []

        pair.phone.onReceiveCommand = { command, reply in
            if ledger.record(command.commandId) {
                applied.append(command)
                Task {
                    try? await pair.phone.sendAck(WatchCommandAck(commandId: command.commandId, result: .applied))
                }
            } else {
                Task {
                    try? await pair.phone.sendAck(WatchCommandAck(commandId: command.commandId, result: .duplicate))
                }
            }
            reply()
        }
        pair.watch.onReceiveAck = { ack in
            try? outbox.acknowledge(ack)
        }

        let command = WatchLogSetCommand(
            workoutId: UUID(),
            exerciseId: UUID(),
            setIndex: 1,
            weight: 185,
            weightUnit: .lb,
            reps: 5
        )
        try outbox.enqueue(command)
        try await outbox.replay(using: pair.watch)
        #expect(outbox.pendingCommands().count == 1)
        #expect(applied.isEmpty)

        pair.watch.setReachable(true)
        try await outbox.replay(using: pair.watch)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(applied.count == 1)
        #expect(applied[0].commandId == command.commandId)
        #expect(applied[0].weight == 185)
        #expect(applied[0].reps == 5)
        #expect(outbox.pendingCommands().isEmpty)
    }

    @Test func corruptOutboxFile_yieldsEmptyPendingQueue() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent(WatchCommandOutbox.defaultFileName)
        try Data("{not-json".utf8).write(to: file)
        let outbox = WatchCommandOutbox(directory: directory)
        #expect(outbox.pendingCommands().isEmpty)
    }

    @Test func lostAckThenResend_stillAppliesOnce() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let pair = InMemoryWatchTransport.makePair(reachable: true)
        let outbox = WatchCommandOutbox(directory: directory)
        let ledger = AppliedCommandLedger(directory: directory.appendingPathComponent("ledger", isDirectory: true))
        var applyCount = 0

        pair.phone.dropNextAck = true
        pair.phone.onReceiveCommand = { command, reply in
            if ledger.record(command.commandId) {
                applyCount += 1
                Task {
                    try? await pair.phone.sendAck(WatchCommandAck(commandId: command.commandId, result: .applied))
                }
            } else {
                Task {
                    try? await pair.phone.sendAck(WatchCommandAck(commandId: command.commandId, result: .duplicate))
                }
            }
            reply()
        }
        pair.watch.onReceiveAck = { ack in
            try? outbox.acknowledge(ack)
        }

        let command = WatchLogSetCommand(
            workoutId: UUID(),
            exerciseId: UUID(),
            setIndex: 1,
            weight: 95,
            weightUnit: .lb,
            reps: 10
        )
        try outbox.enqueue(command)
        try await pair.watch.sendCommand(command)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(applyCount == 1)
        #expect(outbox.pendingCommands().count == 1)

        try await outbox.replay(using: pair.watch)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(applyCount == 1)
        #expect(outbox.pendingCommands().isEmpty)
    }
}
