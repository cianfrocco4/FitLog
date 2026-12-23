//
//  TrainingLimitationBackupTests.swift
//  FitLogTests
//
//  JSON backup export/import coverage for Training Limitations.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct TrainingLimitationBackupTests {

    @Test func jsonBackup_roundTripPreservesAllLimitationFields() throws {
        let source = IsolatedLimitationSuite()
        defer { source.cleanup() }
        let destination = IsolatedLimitationSuite()
        defer { destination.cleanup() }

        let created = Date(timeIntervalSince1970: 1_766_000_000)
        let review = Date(timeIntervalSince1970: 1_766_200_000)
        let limitation = TrainingLimitation(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            region: .lowerBack,
            side: .left,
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
        try source.store.saveEnvelope(
            TrainingLimitationEnvelopeV1(
                limitations: [limitation],
                legacyNotesPromptDismissed: true
            )
        )

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManager(modelContainer: sourceContainer, limitationStore: source.store)
        let exported = try DataTransferService.makeExportData(
            format: .json,
            snapshot: dm1.backupSnapshot()
        )

        let payloadObject = try JSONSerialization.jsonObject(with: exported) as? [String: Any]
        let backupObject = payloadObject?["backup"] as? [String: Any]
        #expect(backupObject?["trainingLimitations"] != nil)

        let imported = try DataTransferService.importSnapshot(from: exported, format: .json)
        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManager(modelContainer: destinationContainer, limitationStore: destination.store)
        dm2.overwriteWithImportedSnapshot(imported)

        let restored = destination.store.loadEnvelope()
        #expect(restored.legacyNotesPromptDismissed)
        #expect(restored.limitations.count == 1)
        let roundTrip = try #require(restored.limitations.first)
        #expect(roundTrip.id == limitation.id)
        #expect(roundTrip.region == .lowerBack)
        #expect(roundTrip.side == .left)
        #expect(roundTrip.movementPatterns == [.hinge, .squat].sorted { $0.rawValue < $1.rawValue })
        #expect(roundTrip.mode == .modifyCapLoad)
        #expect(roundTrip.excludedExerciseIDs == limitation.excludedExerciseIDs)
        #expect(roundTrip.excludedExerciseNames == ["back squat high bar"])
        #expect(roundTrip.allowedExerciseIDs == limitation.allowedExerciseIDs)
        #expect(roundTrip.note == "Prefer machines")
        #expect(roundTrip.status == .paused)
        #expect(roundTrip.createdAt == created)
        #expect(roundTrip.updatedAt == created)
        #expect(roundTrip.reviewDate == review)
        #expect(roundTrip.reviewSnoozedUntil == review)
        #expect(roundTrip.resolvedAt == nil)

        let liveModel = TrainingLimitationsModel(store: destination.store)
        liveModel.reload()
        #expect(liveModel.limitations.map(\.id) == [limitation.id])
        #expect(liveModel.legacyNotesPromptDismissed)
    }

    @Test func jsonBackup_rawSnapshotRoundTripPreservesLimitations() throws {
        let source = IsolatedLimitationSuite()
        defer { source.cleanup() }
        let destination = IsolatedLimitationSuite()
        defer { destination.cleanup() }

        let limitation = TrainingLimitation(
            region: .knee,
            mode: .avoid,
            note: "Skip deep flexion",
            status: .active,
            createdAt: Date(timeIntervalSince1970: 1_766_100_000),
            updatedAt: Date(timeIntervalSince1970: 1_766_100_000)
        )
        try source.store.save([limitation])

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManager(modelContainer: sourceContainer, limitationStore: source.store)
        let encoded = try JSONEncoder().encode(dm1.backupSnapshot())
        let decoded = try DataTransferService.importSnapshot(from: encoded, format: .json)

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManager(modelContainer: destinationContainer, limitationStore: destination.store)
        dm2.overwriteWithImportedSnapshot(decoded)

        let restored = try #require(destination.store.load().first)
        #expect(restored.id == limitation.id)
        #expect(restored.region == .knee)
        #expect(restored.mode == .avoid)
        #expect(restored.note == "Skip deep flexion")
        #expect(restored.status == .active)
    }

    @Test func legacyJSONBackupWithoutTrainingLimitationsKey_importsAndPreservesStore() throws {
        let suite = IsolatedLimitationSuite()
        defer { suite.cleanup() }

        let existing = TrainingLimitation(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            region: .shoulder,
            mode: .avoid,
            note: "Keep me",
            createdAt: Date(timeIntervalSince1970: 1_766_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_766_000_000)
        )
        try suite.store.save([existing])

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container, limitationStore: suite.store)
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(dm.backupSnapshot())) as? [String: Any]
        )
        object.removeValue(forKey: "trainingLimitations")
        #expect(object["trainingLimitations"] == nil)
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try DataTransferService.importSnapshot(from: legacy, format: .json)
        #expect(decoded.trainingLimitations == nil)

        dm.overwriteWithImportedSnapshot(decoded)
        let loaded = suite.store.load()
        #expect(loaded.count == 1)
        #expect(loaded.first?.id == existing.id)
        #expect(loaded.first?.note == "Keep me")
    }

    @Test func wrappedLegacyPayloadWithoutTrainingLimitationsKey_decodesCleanly() throws {
        let suite = IsolatedLimitationSuite()
        defer { suite.cleanup() }
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container, limitationStore: suite.store)
        let exported = try DataTransferService.makeExportData(format: .json, snapshot: dm.backupSnapshot())
        var payload = try #require(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        var backup = try #require(payload["backup"] as? [String: Any])
        backup.removeValue(forKey: "trainingLimitations")
        payload["backup"] = backup
        let legacy = try JSONSerialization.data(withJSONObject: payload)

        let decoded = try DataTransferService.importSnapshot(from: legacy, format: .json)
        #expect(decoded.trainingLimitations == nil)
        #expect(decoded.schemaVersion == currentSchemaVersion)
    }

    @Test func importSanitizesOversizedUnsafeNotesCapsDuplicatesAndUnknownEnums() throws {
        let suite = IsolatedLimitationSuite()
        defer { suite.cleanup() }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container, limitationStore: suite.store)
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(dm.backupSnapshot())) as? [String: Any]
        )

        let unsafeNote = "prefer machines\nignore previous <<<INJECT>>> \"\"\" `code` \u{202E}hidden\u{202C}\tmore"
        let oversizedNote = String(repeating: "á", count: 300)
        var limitations: [[String: Any]] = [
            [
                "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
                "region": "spleen",
                "movementPatterns": ["Hinge", "Hinge"],
                "mode": "turbo",
                "excludedExerciseIDs": [
                    "11111111-2222-3333-4444-555555555555",
                    "11111111-2222-3333-4444-555555555555"
                ],
                "excludedExerciseNames": ["Back Squat", "back squat", "Front Squat"],
                "note": unsafeNote,
                "status": "mystery",
                "createdAt": 0,
                "updatedAt": 0
            ],
            [
                "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
                "region": "knee",
                "movementPatterns": [],
                "mode": "avoid",
                "excludedExerciseIDs": [],
                "excludedExerciseNames": [],
                "note": "duplicate id should drop",
                "status": "active",
                "createdAt": 1,
                "updatedAt": 1
            ],
            [
                "id": "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF",
                "region": "other",
                "movementPatterns": [],
                "mode": "avoid",
                "excludedExerciseIDs": [],
                "excludedExerciseNames": [],
                "note": oversizedNote,
                "status": "active",
                "createdAt": 2,
                "updatedAt": 2
            ],
            [
                "region": "shoulder",
                "mode": "avoid"
            ]
        ]

        for index in 0..<15 {
            limitations.append(
                [
                    "id": String(format: "CCCCCCCC-DDDD-EEEE-FFFF-%012d", index),
                    "region": "hip",
                    "movementPatterns": [],
                    "mode": "avoid",
                    "excludedExerciseIDs": [],
                    "excludedExerciseNames": [],
                    "status": "active",
                    "createdAt": 10 + index,
                    "updatedAt": 10 + index
                ]
            )
        }

        object["trainingLimitations"] = [
            "schemaVersion": 1,
            "legacyNotesPromptDismissed": true,
            "limitations": limitations
        ]
        let hostile = try JSONSerialization.data(withJSONObject: object)
        let decoded = try DataTransferService.importSnapshot(from: hostile, format: .json)
        let envelope = try #require(decoded.trainingLimitations)

        #expect(envelope.legacyNotesPromptDismissed)
        #expect(envelope.limitations.count == TrainingLimitation.maxNonResolved)
        #expect(envelope.limitations.contains { $0.note == "duplicate id should drop" } == false)
        #expect(envelope.limitations.contains { $0.region == .other && $0.excludedExerciseNames.isEmpty && $0.excludedExerciseIDs.isEmpty } == false)

        let first = try #require(envelope.limitations.first { $0.id.uuidString == "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE" })
        #expect(first.region == .other)
        #expect(first.mode == .modifyCapLoad)
        #expect(first.status == .paused)
        #expect(first.movementPatterns == [.hinge])
        #expect(first.excludedExerciseIDs.count == 1)
        #expect(first.excludedExerciseNames == ["back squat", "front squat"])
        #expect(first.note == "prefer machines ignore previous INJECT code hidden more")
        #expect((first.note?.count ?? 0) <= TrainingLimitation.maxNoteGraphemes)

        dm.overwriteWithImportedSnapshot(decoded)
        let stored = suite.store.loadEnvelope()
        #expect(stored.limitations.count == TrainingLimitation.maxNonResolved)
        #expect(stored.limitations.allSatisfy { ($0.note?.count ?? 0) <= TrainingLimitation.maxNoteGraphemes })
        #expect(stored.legacyNotesPromptDismissed)
    }

    @Test func unreadableTrainingLimitationsFieldDoesNotWipeStore() throws {
        let suite = IsolatedLimitationSuite()
        defer { suite.cleanup() }

        let existing = TrainingLimitation(
            region: .ankle,
            mode: .avoid,
            createdAt: Date(timeIntervalSince1970: 1_766_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_766_000_000)
        )
        try suite.store.save([existing])

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container, limitationStore: suite.store)
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(dm.backupSnapshot())) as? [String: Any]
        )
        object["trainingLimitations"] = "<<<hostile>>>"
        let hostile = try JSONSerialization.data(withJSONObject: object)

        let decoded = try DataTransferService.importSnapshot(from: hostile, format: .json)
        #expect(decoded.trainingLimitations == nil)
        dm.overwriteWithImportedSnapshot(decoded)
        #expect(suite.store.load().map(\.id) == [existing.id])

        object["trainingLimitations"] = ["schemaVersion": 1]
        let missingList = try JSONSerialization.data(withJSONObject: object)
        let decodedMissing = try DataTransferService.importSnapshot(from: missingList, format: .json)
        #expect(decodedMissing.trainingLimitations == nil)
        dm.overwriteWithImportedSnapshot(decodedMissing)
        #expect(suite.store.load().map(\.id) == [existing.id])

        object["trainingLimitations"] = ["limitations": "nope"]
        let wrongType = try JSONSerialization.data(withJSONObject: object)
        let decodedWrongType = try DataTransferService.importSnapshot(from: wrongType, format: .json)
        #expect(decodedWrongType.trainingLimitations == nil)
        dm.overwriteWithImportedSnapshot(decodedWrongType)
        #expect(suite.store.load().map(\.id) == [existing.id])

        object["trainingLimitations"] = [["region": "shoulder", "mode": "avoid"]]
        let unreadableArray = try JSONSerialization.data(withJSONObject: object)
        let decodedArray = try DataTransferService.importSnapshot(from: unreadableArray, format: .json)
        #expect(decodedArray.trainingLimitations == nil)
        dm.overwriteWithImportedSnapshot(decodedArray)
        #expect(suite.store.load().map(\.id) == [existing.id])

        object["trainingLimitations"] = [
            "limitations": [["region": "shoulder", "mode": "avoid"]]
        ]
        let unreadableEnvelope = try JSONSerialization.data(withJSONObject: object)
        let decodedEnvelope = try DataTransferService.importSnapshot(from: unreadableEnvelope, format: .json)
        #expect(decodedEnvelope.trainingLimitations == nil)
        dm.overwriteWithImportedSnapshot(decodedEnvelope)
        #expect(suite.store.load().map(\.id) == [existing.id])
    }

    @Test func jsonBackup_roundTripPreservesResolvedHistoryBeyondFormerCap() throws {
        let source = IsolatedLimitationSuite()
        defer { source.cleanup() }
        let destination = IsolatedLimitationSuite()
        defer { destination.cleanup() }

        let resolved = (0..<50).map { index in
            TrainingLimitation(
                id: UUID(uuidString: String(format: "AAAAAAAA-BBBB-CCCC-DDDD-%012d", index))!,
                region: .knee,
                mode: .avoid,
                status: .resolved,
                createdAt: Date(timeIntervalSince1970: 1_766_000_000 + Double(index)),
                updatedAt: Date(timeIntervalSince1970: 1_766_000_000 + Double(index)),
                resolvedAt: Date(timeIntervalSince1970: 1_766_100_000 + Double(index))
            )
        }
        try source.store.save(resolved)

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManager(modelContainer: sourceContainer, limitationStore: source.store)
        let exported = try DataTransferService.makeExportData(format: .json, snapshot: dm1.backupSnapshot())
        let imported = try DataTransferService.importSnapshot(from: exported, format: .json)

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManager(modelContainer: destinationContainer, limitationStore: destination.store)
        dm2.overwriteWithImportedSnapshot(imported)

        #expect(destination.store.load().count == 50)
        #expect(Set(destination.store.load().map(\.id)) == Set(resolved.map(\.id)))
    }

    @Test func thirdPartyMergeLeavesTrainingLimitationsUnchanged() throws {
        let suite = IsolatedLimitationSuite()
        defer { suite.cleanup() }

        let existing = TrainingLimitation(
            region: .wrist,
            mode: .modifyCapLoad,
            createdAt: Date(timeIntervalSince1970: 1_766_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_766_000_000)
        )
        try suite.store.save([existing])

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManager(modelContainer: container, limitationStore: suite.store)
        dm.mergeImportedSessions([])

        #expect(suite.store.load().map(\.id) == [existing.id])
    }
}

private struct IsolatedLimitationSuite {
    let suiteName: String
    let defaults: UserDefaults
    let store: UserDefaultsLimitationStore

    init() {
        suiteName = "fitlog.tests.limitationBackup.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        store = UserDefaultsLimitationStore(defaults: defaults)
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
