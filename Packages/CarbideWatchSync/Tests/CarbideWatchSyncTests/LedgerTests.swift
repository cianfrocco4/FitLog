import Foundation
import Testing
@testable import CarbideWatchSync

@Suite
struct LedgerTests {
    @Test func sameCommandIdTwice_appliesOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let ledger = AppliedCommandLedger(directory: directory, capacity: 8)
        let commandId = UUID()

        #expect(ledger.record(commandId) == true)
        #expect(ledger.contains(commandId))
        #expect(ledger.record(commandId) == false)

        let reloaded = AppliedCommandLedger(directory: directory, capacity: 8)
        #expect(reloaded.contains(commandId))
        #expect(reloaded.record(commandId) == false)
    }

    @Test func ledger_isBounded() {
        let defaults = UserDefaults(suiteName: "carbide.watch.ledger.\(UUID().uuidString)")!
        let ledger = AppliedCommandLedger(userDefaults: defaults, capacity: 2)
        let first = UUID()
        let second = UUID()
        let third = UUID()
        #expect(ledger.record(first))
        #expect(ledger.record(second))
        #expect(ledger.record(third))
        #expect(!ledger.contains(first))
        #expect(ledger.contains(second))
        #expect(ledger.contains(third))
    }
}
