//
//  SideAwareTrainingLimitationTests.swift
//  FitLogTests
//
//  Side-aware training limitations: legacy decode, backup round-trip,
//  unilateral warning targeting, swap preference, and prompt formatting.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct SideAwareTrainingLimitationTests {

    @Test func legacyDecode_missingSideDefaultsToBothWithUnchangedMatching() throws {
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
            }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(
            TrainingLimitationEnvelopeV1.self,
            from: Data(json.utf8)
        )
        let limitation = try #require(decoded.limitations.first)
        #expect(limitation.side == .both)
        #expect(limitation.region == .knee)
        #expect(limitation.mode == .avoid)

        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false
        #expect(
            LimitationExerciseMatcher.match(exercise: squat, limitations: [limitation])
                == .avoid(regions: [.knee])
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: squat,
                limitations: [limitation],
                loggedSide: .left,
                isUnilateral: false
            )
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: squat,
                limitations: [limitation],
                loggedSide: .right,
                isUnilateral: false
            )
        )
    }

    @Test func unknownSideRawValueDecodesAsBoth() throws {
        let json = """
        {
          "id": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
          "region": "shoulder",
          "side": "starboard",
          "movementPatterns": [],
          "mode": "modifyCapLoad",
          "excludedExerciseIDs": [],
          "excludedExerciseNames": [],
          "status": "active",
          "createdAt": 0,
          "updatedAt": 0
        }
        """
        let decoded = try JSONDecoder().decode(TrainingLimitation.self, from: Data(json.utf8))
        #expect(decoded.side == .both)
    }

    @Test func limitationSideAffectsOnlyTheNamedUnilateralSide() {
        #expect(LimitationSide.left.affects(.left))
        #expect(LimitationSide.left.affects(.right) == false)
        #expect(LimitationSide.right.affects(.right))
        #expect(LimitationSide.right.affects(.left) == false)
        #expect(LimitationSide.both.affects(.left))
        #expect(LimitationSide.both.affects(.right))
    }

    @Test func codableRoundTripPreservesLeftRightAndBoth() throws {
        for side in LimitationSide.allCases {
            let original = TrainingLimitation(
                id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
                region: .shoulder,
                side: side,
                mode: .avoid,
                createdAt: Date(timeIntervalSince1970: 1_766_000_000),
                updatedAt: Date(timeIntervalSince1970: 1_766_000_000)
            )
            let data = try JSONEncoder().encode(original)
            let decoded = try JSONDecoder().decode(TrainingLimitation.self, from: data)
            #expect(decoded.side == side)
            #expect(decoded == original)
        }
    }

    @Test func jsonBackup_roundTripPreservesSideAndLegacyMissingSideIsBoth() throws {
        let source = IsolatedSideSuite()
        defer { source.cleanup() }
        let destination = IsolatedSideSuite()
        defer { destination.cleanup() }

        let created = Date(timeIntervalSince1970: 1_766_000_000)
        let limitations = [
            TrainingLimitation(
                id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE1")!,
                region: .knee,
                side: .left,
                mode: .avoid,
                createdAt: created,
                updatedAt: created
            ),
            TrainingLimitation(
                id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE2")!,
                region: .shoulder,
                side: .right,
                mode: .modifyCapLoad,
                createdAt: created.addingTimeInterval(1),
                updatedAt: created.addingTimeInterval(1)
            ),
            TrainingLimitation(
                id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE3")!,
                region: .hip,
                side: .both,
                mode: .avoid,
                createdAt: created.addingTimeInterval(2),
                updatedAt: created.addingTimeInterval(2)
            )
        ]
        try source.store.save(limitations)

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManager(modelContainer: sourceContainer, limitationStore: source.store)
        let exported = try DataTransferService.makeExportData(
            format: .json,
            snapshot: dm1.backupSnapshot()
        )
        let imported = try DataTransferService.importSnapshot(from: exported, format: .json)

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManager(modelContainer: destinationContainer, limitationStore: destination.store)
        dm2.overwriteWithImportedSnapshot(imported)

        let restored = destination.store.load().sorted { $0.createdAt < $1.createdAt }
        #expect(restored.map(\.side) == [.left, .right, .both])

        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(dm1.backupSnapshot())) as? [String: Any]
        )
        var envelope = try #require(object["trainingLimitations"] as? [String: Any])
        var rows = try #require(envelope["limitations"] as? [[String: Any]])
        for index in rows.indices {
            rows[index].removeValue(forKey: "side")
        }
        envelope["limitations"] = rows
        object["trainingLimitations"] = envelope
        let legacy = try JSONSerialization.data(withJSONObject: object)
        let decodedLegacy = try DataTransferService.importSnapshot(from: legacy, format: .json)
        let legacyEnvelope = try #require(decodedLegacy.trainingLimitations)
        #expect(legacyEnvelope.limitations.allSatisfy { $0.side == .both })
    }

    @Test func unilateralWarningTargetsOnlyTheAffectedSide() {
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        let leftKnee = TrainingLimitation(region: .knee, side: .left, mode: .avoid)
        let rightKnee = TrainingLimitation(region: .knee, side: .right, mode: .modifyCapLoad)
        let bothKnee = TrainingLimitation(region: .knee, side: .both, mode: .avoid)

        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [leftKnee],
                loggedSide: .left,
                isUnilateral: true
            )
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [leftKnee],
                loggedSide: .right,
                isUnilateral: true
            ) == false
        )
        #expect(
            LimitationExerciseMatcher.match(
                exercise: splitSquat,
                limitations: [leftKnee],
                loggedSide: .right,
                isUnilateral: true
            ) == .none
        )

        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [rightKnee],
                loggedSide: .right,
                isUnilateral: true
            )
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [rightKnee],
                loggedSide: .left,
                isUnilateral: true
            ) == false
        )

        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [bothKnee],
                loggedSide: .left,
                isUnilateral: true
            )
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [bothKnee],
                loggedSide: .right,
                isUnilateral: true
            )
        )
    }

    @Test func bilateralExerciseStillFlagsForLeftOrRightLimitations() {
        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false
        let leftKnee = TrainingLimitation(region: .knee, side: .left, mode: .avoid)
        let rightKnee = TrainingLimitation(region: .knee, side: .right, mode: .modifyCapLoad)

        #expect(
            LimitationExerciseMatcher.match(exercise: squat, limitations: [leftKnee])
                == .avoid(regions: [.knee])
        )
        #expect(
            LimitationExerciseMatcher.match(exercise: squat, limitations: [rightKnee])
                == .modifyCapLoad(regions: [.knee])
        )
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: squat,
                limitations: [leftKnee],
                loggedSide: .right,
                isUnilateral: false
            )
        )

        let notice = LimitationOverloadAdjuster.apply(
            recommendation: AdaptiveOverloadRecommendation(
                kind: .maintain,
                targetWeightLb: 135,
                targetReps: 8,
                targetSets: 3,
                targetRPE: 7,
                headline: "Hold",
                factors: [],
                confidence: .medium,
                disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
            ),
            match: .avoid(regions: [.knee]),
            lastTopWeightLb: 135,
            lastReps: 8,
            lastSets: 3,
            displayUnit: .pounds,
            matchedLimitations: [leftKnee]
        )
        #expect(notice.notice?.headline == "Flagged to avoid (Left Knee) — swap exercise")
        #expect(notice.notice?.detail == LimitationCopy.clinicianNotice)
    }

    @Test func swapPreferenceRanksUnilateralAheadOfBilateralLoadingAffectedSide() {
        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        var legPress = catalogExercise("Leg Press")
        legPress.isUnilateral = false

        let leftKnee = TrainingLimitation(region: .knee, side: .left, mode: .modifyCapLoad)
        let tied = LimitationSwapRanker.partition(
            candidates: [(squat, 90), (legPress, 90), (splitSquat, 90)],
            limitations: [leftKnee],
            searchActive: false
        )

        #expect(tied.recommended.map(\.exercise.id) == [splitSquat.id, squat.id, legPress.id])
        #expect(tied.badges[squat.id]?.accessibilityLabel.contains("Left Knee") == true)
        #expect(LimitationSwapRanker.sidePreferenceRank(exercise: splitSquat, limitations: [leftKnee]) == 2)
        #expect(LimitationSwapRanker.sidePreferenceRank(exercise: squat, limitations: [leftKnee]) == 0)

        let scored = LimitationSwapRanker.partition(
            candidates: [(squat, 95), (legPress, 90), (splitSquat, 70)],
            limitations: [leftKnee],
            searchActive: false
        )
        #expect(scored.recommended.map(\.exercise.id) == [squat.id, legPress.id, splitSquat.id])
    }

    @Test func sidedSwapRankingDoesNotBoostUnrelatedUnilateralExercises() {
        var curl = catalogExercise("Barbell Bicep Curl")
        curl.isUnilateral = false
        var singleArmRow = catalogExercise("Single-Arm Dumbbell Row")
        singleArmRow.isUnilateral = true
        let leftKnee = TrainingLimitation(region: .knee, side: .left, mode: .avoid)
        let result = LimitationSwapRanker.partition(
            candidates: [(curl, 80), (singleArmRow, 60)],
            limitations: [leftKnee],
            searchActive: false
        )
        #expect(result.recommended.map(\.exercise.id) == [curl.id, singleArmRow.id])
        #expect(LimitationSwapRanker.sidePreferenceRank(exercise: singleArmRow, limitations: [leftKnee]) == 1)
    }

    @Test func mixedLimitationSidesKeepEachRegionPairedWithItsOwnSide() {
        let leftKnee = TrainingLimitation(region: .knee, side: .left, mode: .avoid)
        let bothShoulder = TrainingLimitation(region: .shoulder, side: .both, mode: .modifyCapLoad)
        #expect(
            LimitationCopy.joinedFlaggedTitles(from: [leftKnee, bothShoulder])
                == "Left Knee, Shoulder"
        )
    }

    @Test func swapPreferenceLeavesOrderUnchangedWhenEveryLimitationIsBoth() {
        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true

        let bothKnee = TrainingLimitation(region: .knee, side: .both, mode: .modifyCapLoad)
        let result = LimitationSwapRanker.partition(
            candidates: [(squat, 95), (splitSquat, 70)],
            limitations: [bothKnee],
            searchActive: false
        )
        #expect(result.recommended.map(\.exercise.id) == [squat.id, splitSquat.id])

        let unsorted = LimitationSwapRanker.partition(
            candidates: [(splitSquat, 70), (squat, 95)],
            limitations: [bothKnee],
            searchActive: false
        )
        #expect(unsorted.recommended.map(\.exercise.id) == [squat.id, splitSquat.id])
    }

    @Test func promptBlockFormatsLeftRightAndBothWithoutBloatingBoth() {
        let left = TrainingLimitation(region: .shoulder, side: .left, mode: .avoid)
        let right = TrainingLimitation(region: .knee, side: .right, mode: .modifyCapLoad)
        let both = TrainingLimitation(region: .hip, side: .both, mode: .avoid)

        let block = LimitationPromptBlock.build(active: [left, right, both])
        #expect(block.contains("Left shoulder — avoid"))
        #expect(block.contains("Right knee — modify/cap load"))
        #expect(block.contains("Hip — avoid"))
        #expect(block.contains("Both hip") == false)
        #expect(block.contains("Both Hip") == false)
        #expect(LimitationPromptBlock.guardrailInstruction.contains("general fitness guidance, not medical advice"))
        #expect(LimitationCopy.preferencesFooter.contains("not medical advice"))
        #expect(LimitationCopy.clinicianNotice.contains("qualified clinician"))
    }

    private func catalogExercise(_ name: String) -> Exercise {
        StrengthExerciseSeed.allExercises().first { $0.name == name }
            ?? Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.quads])
    }
}

private struct IsolatedSideSuite {
    let suiteName: String
    let defaults: UserDefaults
    let store: UserDefaultsLimitationStore

    init() {
        suiteName = "fitlog.tests.limitationSide.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        store = UserDefaultsLimitationStore(defaults: defaults)
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
