//
//  WeeklyRecapStoreTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
struct WeeklyRecapStoreTests {
    @Test func seenAndDismissed_persistPerISOWeek() {
        let defaults = UserDefaults(suiteName: "fitlog.weeklyRecap.tests.\(UUID().uuidString)")!
        let store = UserDefaultsWeeklyRecapStore(defaults: defaults)
        store.markSeen(weekKey: "2026-W52")
        #expect(store.isSeen(weekKey: "2026-W52"))
        #expect(store.isDismissed(weekKey: "2026-W52") == false)
        store.markDismissed(weekKey: "2026-W52")
        #expect(store.isDismissed(weekKey: "2026-W52"))
        #expect(store.isSeen(weekKey: "2026-W53") == false)
        store.clear()
        #expect(defaults.data(forKey: UserDefaultsWeeklyRecapStore.storageKey) == nil)
    }

    @Test @MainActor func eraseAllAppData_clearsWeeklyRecapState() throws {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dm = DataManager(modelContainer: container)
        let store = UserDefaultsWeeklyRecapStore()
        store.markDismissed(weekKey: "2026-W52")
        #expect(store.isDismissed(weekKey: "2026-W52"))

        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(UserDefaults.standard.data(forKey: UserDefaultsWeeklyRecapStore.storageKey) == nil)
        #expect(UserDefaultsWeeklyRecapStore().isDismissed(weekKey: "2026-W52") == false)
    }
}
