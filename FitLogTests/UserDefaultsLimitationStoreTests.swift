//
//  UserDefaultsLimitationStoreTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
struct UserDefaultsLimitationStoreTests {
    @Test func st1_roundTripAllFieldsInIsolatedSuite() throws {
        let suite = "fitlog.tests.limitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLimitationStore(defaults: defaults)
        let created = Date(timeIntervalSince1970: 1_766_000_000)
        let review = Date(timeIntervalSince1970: 1_766_200_000)
        let limitation = TrainingLimitation(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            region: .lowerBack,
            side: .right,
            movementPatterns: [.hinge, .squat],
            mode: .modifyCapLoad,
            excludedExerciseIDs: [UUID(uuidString: "11111111-2222-3333-4444-555555555555")!],
            excludedExerciseNames: ["Back Squat (High Bar)"],
            allowedExerciseIDs: [UUID(uuidString: "66666666-7777-8888-9999-000000000000")!],
            note: "Prefer machines",
            status: .paused,
            createdAt: created,
            updatedAt: created,
            reviewDate: review,
            reviewSnoozedUntil: review,
            resolvedAt: nil
        )
        try store.saveEnvelope(
            TrainingLimitationEnvelopeV1(
                limitations: [limitation],
                legacyNotesPromptDismissed: true
            )
        )

        let loaded = store.loadEnvelope()
        #expect(loaded.schemaVersion == 1)
        #expect(loaded.legacyNotesPromptDismissed)
        #expect(loaded.limitations.count == 1)
        let roundTrip = try #require(loaded.limitations.first)
        #expect(roundTrip.id == limitation.id)
        #expect(roundTrip.region == .lowerBack)
        #expect(roundTrip.side == .right)
        #expect(roundTrip.movementPatterns == [.hinge, .squat].sorted { $0.rawValue < $1.rawValue })
        #expect(roundTrip.mode == .modifyCapLoad)
        #expect(roundTrip.excludedExerciseIDs == limitation.excludedExerciseIDs)
        #expect(roundTrip.excludedExerciseNames == ["back squat high bar"])
        #expect(roundTrip.allowedExerciseIDs == limitation.allowedExerciseIDs)
        #expect(roundTrip.note == "Prefer machines")
        #expect(roundTrip.status == .paused)
        #expect(roundTrip.createdAt == created)
        #expect(roundTrip.reviewDate == review)
        #expect(roundTrip.reviewSnoozedUntil == review)
    }

    @Test func st2_corruptJSONReturnsEmptyListWithoutCrashing() {
        let suite = "fitlog.tests.limitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not-json".utf8), forKey: UserDefaultsLimitationStore.storageKey)

        let store = UserDefaultsLimitationStore(defaults: defaults)
        #expect(store.load().isEmpty)
        #expect(store.loadEnvelope() == .empty)
    }

    @Test func st3_unknownEnumRawValuesDecodeAsOtherAndModifyCapLoad() throws {
        let json = """
        {
          "schemaVersion": 1,
          "legacyNotesPromptDismissed": false,
          "limitations": [
            {
              "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
              "region": "spleen",
              "movementPatterns": [],
              "mode": "turbo",
              "excludedExerciseIDs": [],
              "excludedExerciseNames": [],
              "note": null,
              "status": "mystery",
              "createdAt": 0,
              "updatedAt": 0
            }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(
            TrainingLimitationEnvelopeV1.self,
            from: Data(json.utf8)
        )
        let limitation = try #require(decoded.limitations.first)
        #expect(limitation.region == .other)
        #expect(limitation.mode == .modifyCapLoad)
        #expect(limitation.status == .paused)
        #expect(limitation.allowedExerciseIDs.isEmpty)
        #expect(limitation.side == .both)
    }

    @Test func oneCorruptRecordDoesNotDropSiblingLimitations() throws {
        let json = """
        {
          "schemaVersion": 1,
          "legacyNotesPromptDismissed": false,
          "limitations": [
            {
              "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
              "region": "knee",
              "movementPatterns": [],
              "mode": "avoid",
              "excludedExerciseIDs": [],
              "excludedExerciseNames": [],
              "status": "active",
              "createdAt": 0,
              "updatedAt": 0
            },
            {
              "region": "shoulder",
              "mode": "avoid"
            }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(
            TrainingLimitationEnvelopeV1.self,
            from: Data(json.utf8)
        )
        #expect(decoded.limitations.count == 1)
        #expect(decoded.limitations.first?.region == .knee)
    }

    @Test @MainActor func st4_eraseAllAppDataRemovesLimitationsKey() throws {
        let defaults = UserDefaults.standard
        let payload = try JSONEncoder().encode(TrainingLimitationEnvelopeV1.empty)
        defaults.set(payload, forKey: UserDefaultsLimitationStore.storageKey)
        #expect(defaults.data(forKey: UserDefaultsLimitationStore.storageKey) != nil)

        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(defaults.data(forKey: UserDefaultsLimitationStore.storageKey) == nil)
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitLogMigrationPlan.self,
            configurations: config
        )
    }

    @Test @MainActor func st5_legacyNotesBridgePromptShownOnceAndDismissPersists() {
        let previous = SplitBuilderPreferencesStore.load()
        defer { SplitBuilderPreferencesStore.save(previous) }

        var state = previous
        state.limitationsNotes = "Knee discomfort on deep squats"
        SplitBuilderPreferencesStore.save(state)

        let suite = "fitlog.tests.limitations.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsLimitationStore(defaults: defaults)
        let model = TrainingLimitationsModel(store: store)

        let notes = SplitBuilderPreferencesStore.load().limitationsNotes ?? ""
        #expect(!notes.isEmpty)
        #expect(model.legacyNotesPromptDismissed == false)

        model.dismissLegacyNotesPrompt()
        #expect(model.legacyNotesPromptDismissed)
        #expect(store.loadEnvelope().legacyNotesPromptDismissed)

        let reloaded = TrainingLimitationsModel(store: store)
        #expect(reloaded.legacyNotesPromptDismissed)
    }
}
