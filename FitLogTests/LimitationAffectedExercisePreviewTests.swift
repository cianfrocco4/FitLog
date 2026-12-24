//
//  LimitationAffectedExercisePreviewTests.swift
//  FitLogTests
//
//  Live affected-exercise preview uses the real side-aware matcher.
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct LimitationAffectedExercisePreviewTests {
    @Test func leftLimitationFlagsOnlyLeftSideOnUnilateralExercise() {
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        let preview = LimitationAffectedExercisePreview.make(
            library: [splitSquat],
            region: .knee,
            side: .left,
            mode: .avoid
        )

        #expect(preview.flaggedCount == 1)
        #expect(preview.items.first?.logging == .left)
        #expect(preview.items.first?.match == .avoid(regions: [.knee]))
        #expect(preview.items.first?.accessibilityLabel.contains("left-side") == true)
        #expect(
            LimitationExerciseMatcher.warns(
                exercise: splitSquat,
                limitations: [
                    LimitationAffectedExercisePreview.draftLimitation(
                        region: .knee,
                        side: .left,
                        mode: .avoid
                    )
                ],
                loggedSide: .right,
                isUnilateral: true
            ) == false
        )
    }

    @Test func rightLimitationFlagsOnlyRightSideOnUnilateralExercise() {
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        let preview = LimitationAffectedExercisePreview.make(
            library: [splitSquat],
            region: .knee,
            side: .right,
            mode: .modifyCapLoad
        )

        #expect(preview.items.first?.logging == .right)
        #expect(preview.items.first?.match == .modifyCapLoad(regions: [.knee]))
        #expect(preview.modifyCount == 1)
        #expect(preview.avoidCount == 0)
    }

    @Test func bothLimitationFlagsBothUnilateralSides() {
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        let preview = LimitationAffectedExercisePreview.make(
            library: [splitSquat],
            region: .knee,
            side: .both,
            mode: .avoid
        )

        #expect(preview.items.first?.logging == .bothSides)
        #expect(preview.items.first?.isUnilateral == true)
    }

    @Test func bilateralExerciseFlagsForLeftRightAndBoth() {
        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false

        for side in LimitationSide.allCases {
            let preview = LimitationAffectedExercisePreview.make(
                library: [squat],
                region: .knee,
                side: side,
                mode: .avoid
            )
            #expect(preview.flaggedCount == 1)
            #expect(preview.items.first?.logging == .bilateral)
            #expect(preview.items.first?.isUnilateral == false)
        }
    }

    @Test func multipleActiveLimitationsUnionMatchesAndPreferAvoid() {
        var squat = catalogExercise("Back Squat (High Bar)")
        squat.isUnilateral = false
        var splitSquat = catalogExercise("Bulgarian Split Squat")
        splitSquat.isUnilateral = true
        let curl = catalogExercise("Barbell Bicep Curl")

        let preview = LimitationAffectedExercisePreview.make(
            library: [squat, splitSquat, curl],
            limitations: [
                TrainingLimitation(region: .knee, side: .left, mode: .modifyCapLoad),
                TrainingLimitation(region: .knee, side: .right, mode: .avoid),
                TrainingLimitation(region: .elbow, mode: .avoid),
                TrainingLimitation(region: .shoulder, mode: .avoid, status: .paused)
            ]
        )

        let names = Set(preview.items.map(\.name))
        #expect(names.contains("Back Squat (High Bar)"))
        #expect(names.contains("Bulgarian Split Squat"))
        #expect(names.contains("Barbell Bicep Curl"))
        #expect(preview.items.first { $0.name == "Back Squat (High Bar)" }?.match == .avoid(regions: [.knee]))
        #expect(preview.items.first { $0.name == "Bulgarian Split Squat" }?.logging == .bothSides)
        #expect(preview.avoidCount >= 2)
    }

    @Test func emptyLibraryAndNoMatchStatesStayExplicit() {
        let emptyLibrary = LimitationAffectedExercisePreview.make(
            library: [],
            region: .knee,
            side: .left,
            mode: .avoid
        )
        #expect(emptyLibrary.isEmpty)
        #expect(emptyLibrary.emptyMessage == LimitationCopy.previewEmptyLibrary)

        let curl = catalogExercise("Barbell Bicep Curl")
        let noMatch = LimitationAffectedExercisePreview.make(
            library: [curl],
            region: .ankle,
            side: .both,
            mode: .avoid
        )
        #expect(noMatch.isEmpty)
        #expect(noMatch.emptyMessage == LimitationCopy.previewNoMatches)
        #expect(noMatch.headline == LimitationCopy.flagsLibraryCount(0))

        let pausedOnly = LimitationAffectedExercisePreview.make(
            library: [catalogExercise("Back Squat (High Bar)")],
            limitations: [TrainingLimitation(region: .knee, mode: .avoid, status: .paused)]
        )
        #expect(pausedOnly.emptyMessage == LimitationCopy.previewNoActiveLimitations)

        let otherWithoutExercises = LimitationAffectedExercisePreview.make(
            library: [curl],
            region: .other,
            side: .both,
            mode: .avoid
        )
        #expect(otherWithoutExercises.emptyMessage == LimitationCopy.previewOtherNeedsExercises)
    }

    @Test func previewUsesDisplayNameForMatchingAndLabels() {
        let exercise = Exercise(
            id: UUID(),
            name: "Mystery Lift",
            description: "",
            targetedMuscles: [.chest]
        )
        let canonical = LimitationAffectedExercisePreview.make(
            library: [exercise],
            region: .knee,
            side: .both,
            mode: .avoid
        )
        #expect(canonical.isEmpty)

        let preview = LimitationAffectedExercisePreview.make(
            library: [exercise],
            region: .knee,
            side: .both,
            mode: .avoid,
            displayName: { _ in "Back Squat" }
        )
        #expect(preview.flaggedCount == 1)
        #expect(preview.items.first?.name == "Back Squat")
    }

    @Test func otherLimitationPreviewUsesSavedExplicitExercises() {
        let curl = catalogExercise("Barbell Bicep Curl")
        let squat = catalogExercise("Back Squat (High Bar)")
        let preview = LimitationAffectedExercisePreview.make(
            library: [curl, squat],
            limitations: [
                TrainingLimitation(
                    region: .other,
                    mode: .avoid,
                    excludedExerciseIDs: [curl.id],
                    excludedExerciseNames: [curl.name]
                )
            ]
        )
        #expect(preview.flaggedCount == 1)
        #expect(preview.items.first?.name == "Barbell Bicep Curl")
        #expect(!preview.isEmpty)
    }

    @Test func previewCopyStaysNonMedical() {
        #expect(LimitationCopy.preferencesFooter.localizedCaseInsensitiveContains("not medical advice"))
        #expect(!LimitationCopy.previewSectionTitle.localizedCaseInsensitiveContains("diagnos"))
        #expect(!LimitationCopy.previewNoMatches.localizedCaseInsensitiveContains("treat"))
    }

    private func catalogExercise(_ name: String) -> Exercise {
        StrengthExerciseSeed.allExercises().first { $0.name == name }
            ?? Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.quads])
    }
}
