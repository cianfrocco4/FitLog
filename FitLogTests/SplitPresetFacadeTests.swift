//
//  SplitPresetFacadeTests.swift
//  FitLogTests
//
//  DataManager façade methods used by SplitPresetBrowser after StoreContainer extraction.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct SplitPresetFacadeTests {

    @Test func saveSplitPreset_thenLoadSplitPresets_returnsSavedPreset_newestFirst() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(dm.saveSplitPreset(
            name: "Older Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2]
        ))
        Thread.sleep(forTimeInterval: 0.02)
        #expect(dm.saveSplitPreset(
            name: "Newer Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 4,
            preferredWeekdays: [1, 3]
        ))

        let loaded = dm.loadSplitPresets()
        #expect(loaded.map(\.name) == ["Newer Split", "Older Split"])
        #expect(loaded.first?.sessionsPerWeek == 4)
    }

    @Test func splitPresetDomain_matchesStoreToDomain() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(dm.saveSplitPreset(
            name: "Domain Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 5],
            notes: "Keep notes"
        ))
        let preset = try #require(dm.loadSplitPresets().first)
        let facade = dm.splitPresetDomain(preset)
        let store = dm.splitPresetStore.toDomain(preset)

        #expect(facade.name == store.name)
        #expect(facade.sessionsPerWeek == store.sessionsPerWeek)
        #expect(facade.preferredWeekdays == store.preferredWeekdays)
        #expect(facade.days.map(\.name) == store.days.map(\.name))
        #expect(facade.days.map { $0.slots.map(\.label) } == store.days.map { $0.slots.map(\.label) })
        #expect(facade.days.map { $0.slots.map(\.sets) } == store.days.map { $0.slots.map(\.sets) })
        #expect(facade.days.map { $0.slots.map(\.reps) } == store.days.map { $0.slots.map(\.reps) })
        #expect(facade.name == "Domain Split")
        #expect(facade.preferredWeekdays == [2, 5])
        #expect(facade.days.first?.slots.first?.label == "Bench Press")
    }

    @Test func deleteSplitPreset_removesPresetAndCascadesDaysAndSlots() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(dm.saveSplitPreset(
            name: "Cascade Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2]
        ))
        let preset = try #require(dm.loadSplitPresets().first)
        let presetId = preset.presetId
        #expect(!preset.days.isEmpty)
        #expect(preset.days.contains(where: { !$0.slots.isEmpty }))

        #expect(dm.deleteSplitPreset(id: presetId))
        #expect(dm.loadSplitPresets().isEmpty)

        let verifyContext = ModelContext(container)
        #expect(try verifyContext.fetch(FetchDescriptor<SDSplitPresetV2>()).isEmpty)
        #expect(try verifyContext.fetch(FetchDescriptor<SDSplitPresetDayV2>()).isEmpty)
        #expect(try verifyContext.fetch(FetchDescriptor<SDSplitPresetSlotV2>()).isEmpty)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.loadSplitPresets().isEmpty)
        #expect(reloaded.splitPresetStore.preset(byId: presetId) == nil)
    }

    @Test func deleteSplitPreset_unknownId_returnsFalse() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(dm.saveSplitPreset(
            name: "Keep Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2]
        ))
        #expect(dm.deleteSplitPreset(id: UUID()) == false)
        #expect(dm.loadSplitPresets().map(\.name) == ["Keep Split"])
    }

    @Test func browserPath_savedViaDataManager_isVisibleViaLoadSplitPresets() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(dm.loadSplitPresets().isEmpty)
        #expect(dm.saveSplitPreset(
            name: "Browser Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6]
        ))

        let visible = dm.loadSplitPresets()
        #expect(visible.count == 1)
        #expect(visible.first?.name == "Browser Split")

        let preset = try #require(visible.first)
        let domain = dm.splitPresetDomain(preset)
        #expect(domain.name == "Browser Split")
        #expect(domain.sessionsPerWeek == 3)
        #expect(domain.preferredWeekdays == [2, 4, 6])
        #expect(domain.days.first?.name == "Push")
        #expect(domain.days.first?.slots.first?.label == "Bench Press")
    }
}
