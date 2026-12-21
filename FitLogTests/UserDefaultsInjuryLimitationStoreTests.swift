//
//  UserDefaultsInjuryLimitationStoreTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct UserDefaultsInjuryLimitationStoreTests {
    @Test func crudRoundTripSurvivesReload() throws {
        let suite = "fitlog.tests.injuryLimitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsInjuryLimitationStore(defaults: defaults)
        let stamp = Date(timeIntervalSince1970: 1_766_100_000)
        let shoulder = InjuryLimitation(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            region: .shoulder,
            severity: .avoid,
            note: "Skip overhead work",
            isActive: true,
            updatedAt: stamp
        )
        try store.upsert(shoulder)

        let reloaded = UserDefaultsInjuryLimitationStore(defaults: defaults)
        let loaded = try #require(reloaded.reload().first)
        #expect(loaded.id == shoulder.id)
        #expect(loaded.region == .shoulder)
        #expect(loaded.severity == .avoid)
        #expect(loaded.note == "Skip overhead work")
        #expect(loaded.isActive)
        #expect(abs(loaded.updatedAt.timeIntervalSince(stamp)) < 1)

        try reloaded.setActive(id: shoulder.id, isActive: false)
        #expect(reloaded.loadActive().isEmpty)
        #expect(reloaded.loadAll().first?.isActive == false)

        try reloaded.setActive(id: shoulder.id, isActive: true)
        #expect(reloaded.loadActive().count == 1)

        var edited = try #require(reloaded.loadAll().first)
        edited.severity = .modifyLighten
        edited.note = "Keep ROM controlled"
        edited.updatedAt = stamp.addingTimeInterval(60)
        try reloaded.upsert(edited)
        let afterEdit = try #require(UserDefaultsInjuryLimitationStore(defaults: defaults).loadAll().first)
        #expect(afterEdit.severity == .modifyLighten)
        #expect(afterEdit.note == "Keep ROM controlled")

        try reloaded.delete(id: shoulder.id)
        #expect(UserDefaultsInjuryLimitationStore(defaults: defaults).loadAll().isEmpty)
    }

    @Test func replaceAllAndMissingDelete() throws {
        let suite = "fitlog.tests.injuryLimitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsInjuryLimitationStore(defaults: defaults)
        try store.replaceAll([
            InjuryLimitation(region: .knee, severity: .modifyLighten, note: "Machines"),
            InjuryLimitation(region: .lowerBack, severity: .avoid, isActive: false)
        ])
        #expect(store.loadAll().count == 2)
        #expect(store.loadActive().map(\.region) == [.knee])

        #expect(throws: InjuryLimitationStoreError.notFound) {
            try store.delete(id: UUID())
        }
        #expect(throws: InjuryLimitationStoreError.notFound) {
            try store.setActive(id: UUID(), isActive: false)
        }
    }

    @Test func facadePreservesExistingTrainingLimitationFields() throws {
        let suite = "fitlog.tests.injuryLimitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let backing = UserDefaultsLimitationStore(defaults: defaults)
        let existing = TrainingLimitation(
            region: .hip,
            movementPatterns: [.hinge],
            mode: .avoid,
            excludedExerciseNames: ["Romanian Deadlift"],
            note: "Hinge only",
            status: .active
        )
        try backing.save([existing])

        let store = UserDefaultsInjuryLimitationStore(defaults: defaults)
        var mapped = try #require(store.loadAll().first)
        mapped.note = "Updated note"
        try store.upsert(mapped)

        let preserved = try #require(backing.load().first)
        #expect(preserved.movementPatterns == [.hinge])
        #expect(preserved.excludedExerciseNames.contains("romanian deadlift"))
        #expect(preserved.note == "Updated note")
    }

    @Test func resolvedLimitationsStayResolvedThroughFacadeWrites() throws {
        let suite = "fitlog.tests.injuryLimitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let backing = UserDefaultsLimitationStore(defaults: defaults)
        let resolvedAt = Date(timeIntervalSince1970: 1_766_200_000)
        let resolved = TrainingLimitation(
            region: .knee,
            mode: .avoid,
            note: "Cleared",
            status: .resolved,
            resolvedAt: resolvedAt
        )
        try backing.save([resolved])

        let store = UserDefaultsInjuryLimitationStore(defaults: defaults)
        var mapped = try #require(store.loadAll().first)
        #expect(mapped.isActive == false)
        #expect(mapped.isResolved)
        mapped.note = "Still resolved"
        try store.upsert(mapped)
        try store.setActive(id: resolved.id, isActive: false)
        try store.replaceAll(store.loadAll())

        let preserved = try #require(backing.load().first)
        #expect(preserved.status == .resolved)
        #expect(preserved.resolvedAt == resolvedAt)
        #expect(preserved.note == "Still resolved")
        #expect(store.loadActive().isEmpty)

        let inserted = InjuryLimitation(
            region: .shoulder,
            severity: .modifyLighten,
            isActive: false,
            isResolved: true
        )
        try store.upsert(inserted)
        let storedInsert = try #require(backing.load().first { $0.id == inserted.id })
        #expect(storedInsert.status == .resolved)

        var paused = InjuryLimitation(region: .hip, severity: .avoid, isActive: false)
        try store.upsert(paused)
        paused.isResolved = true
        try store.upsert(paused)
        let storedPaused = try #require(backing.load().first { $0.id == paused.id })
        #expect(storedPaused.status == .resolved)
    }

    @Test func corruptPayloadReloadsEmpty() {
        let suite = "fitlog.tests.injuryLimitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("not-json".utf8), forKey: UserDefaultsInjuryLimitationStore.storageKey)
        let store = UserDefaultsInjuryLimitationStore(defaults: defaults)
        #expect(store.reload().isEmpty)
        #expect(store.loadActive().isEmpty)
    }
}
