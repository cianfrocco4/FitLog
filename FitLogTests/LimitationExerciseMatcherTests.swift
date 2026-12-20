//
//  LimitationExerciseMatcherTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LimitationExerciseMatcherTests {
    @Test func m1_shoulderAvoidFlagsOverheadPress() {
        let exercise = catalogExercise("Overhead Barbell Press")
        let result = LimitationExerciseMatcher.match(
            exercise: exercise,
            limitations: [limitation(region: .shoulder, mode: .avoid)]
        )
        #expect(result == .avoid(regions: [.shoulder]))
    }

    @Test func m2_shoulderDoesNotFlagTricepsIsolationPushdown() {
        let exercise = catalogExercise("Tricep Pushdown")
        let result = LimitationExerciseMatcher.match(
            exercise: exercise,
            limitations: [limitation(region: .shoulder, mode: .avoid)]
        )
        #expect(result == .none)
    }

    @Test func m3_shoulderFlagsOverheadTricepsExtension() {
        let exercise = catalogExercise("Overhead Tricep Extension")
        let result = LimitationExerciseMatcher.match(
            exercise: exercise,
            limitations: [limitation(region: .shoulder, mode: .modifyCapLoad)]
        )
        #expect(result == .modifyCapLoad(regions: [.shoulder]))
    }

    @Test func m4_elbowFlagsCurlButNotLegExtension() {
        let curl = catalogExercise("Barbell Bicep Curl")
        let legExtension = catalogExercise("Leg Extension")
        let elbow = [limitation(region: .elbow, mode: .avoid)]
        #expect(LimitationExerciseMatcher.match(exercise: curl, limitations: elbow) == .avoid(regions: [.elbow]))
        #expect(LimitationExerciseMatcher.match(exercise: legExtension, limitations: elbow) == .none)
    }

    @Test func m5_wristFlagsFarmerCarryAndWristCurl() {
        let carry = catalogExercise("Farmer Carry")
        let wristCurl = catalogExercise("Barbell Wrist Curl")
        let wrist = [limitation(region: .wrist, mode: .modifyCapLoad)]
        #expect(LimitationExerciseMatcher.match(exercise: carry, limitations: wrist) == .modifyCapLoad(regions: [.wrist]))
        #expect(LimitationExerciseMatcher.match(exercise: wristCurl, limitations: wrist) == .modifyCapLoad(regions: [.wrist]))
    }

    @Test func m6_neckFlagsShrug() {
        let shrug = catalogExercise("Barbell Shrug")
        let result = LimitationExerciseMatcher.match(
            exercise: shrug,
            limitations: [limitation(region: .neck, mode: .avoid)]
        )
        #expect(result == .avoid(regions: [.neck]))
    }

    @Test func m7_upperBackFlagsRowAndPullUpButNotFacePullIsolation() {
        let row = catalogExercise("Seated Cable Row")
        let pullUp = catalogExercise("Pull-Up")
        let facePull = catalogExercise("Face Pull")
        let upper = [limitation(region: .upperBack, mode: .avoid)]
        #expect(LimitationExerciseMatcher.match(exercise: row, limitations: upper) == .avoid(regions: [.upperBack]))
        #expect(LimitationExerciseMatcher.match(exercise: pullUp, limitations: upper) == .avoid(regions: [.upperBack]))
        #expect(LimitationExerciseMatcher.match(exercise: facePull, limitations: upper) == .none)
    }

    @Test func m8_lowerBackFlagsDeadliftButNotLegCurl() {
        let deadlift = catalogExercise("Deadlift (Conventional)")
        let legCurl = catalogExercise("Lying Leg Curl")
        let lower = [limitation(region: .lowerBack, mode: .modifyCapLoad)]
        #expect(LimitationExerciseMatcher.match(exercise: deadlift, limitations: lower) == .modifyCapLoad(regions: [.lowerBack]))
        #expect(LimitationExerciseMatcher.match(exercise: legCurl, limitations: lower) == .none)
    }

    @Test func m9_hipFlagsHingeAndLungeButNotIsolationCurl() {
        let rdl = catalogExercise("Romanian Deadlift")
        let lunge = catalogExercise("Walking Lunges")
        let isolation = catalogExercise("Cable Glute Kickback")
        let hip = [limitation(region: .hip, mode: .avoid)]
        #expect(LimitationExerciseMatcher.match(exercise: rdl, limitations: hip) == .avoid(regions: [.hip]))
        #expect(LimitationExerciseMatcher.match(exercise: lunge, limitations: hip) == .avoid(regions: [.hip]))
        #expect(LimitationExerciseMatcher.match(exercise: isolation, limitations: hip) == .none)
    }

    @Test func m10_kneeFlagsSquatAndLegPress() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let press = catalogExercise("Leg Press")
        let knee = [limitation(region: .knee, mode: .avoid)]
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: knee) == .avoid(regions: [.knee]))
        #expect(LimitationExerciseMatcher.match(exercise: press, limitations: knee) == .avoid(regions: [.knee]))
    }

    @Test func m11_ankleFlagsCalfRaise() {
        let calf = catalogExercise("Standing Calf Raise")
        let result = LimitationExerciseMatcher.match(
            exercise: calf,
            limitations: [limitation(region: .ankle, mode: .modifyCapLoad)]
        )
        #expect(result == .modifyCapLoad(regions: [.ankle]))
    }

    @Test func m12_otherMatchesExplicitExclusionsOnly() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let other = limitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [squat.id],
            excludedExerciseNames: [squat.name]
        )
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: [other]) == .avoid(regions: [.other]))
        let bench = catalogExercise("Barbell Bench Press")
        #expect(LimitationExerciseMatcher.match(exercise: bench, limitations: [other]) == .none)
    }

    @Test func m13_allowListSkipsOtherwiseMatchingExercise() {
        let press = catalogExercise("Overhead Barbell Press")
        let allowed = limitation(
            region: .shoulder,
            mode: .avoid,
            allowedExerciseIDs: [press.id]
        )
        #expect(LimitationExerciseMatcher.match(exercise: press, limitations: [allowed]) == .none)
    }

    @Test func m14_pausedAndResolvedLimitationsAreIgnored() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let paused = limitation(region: .knee, mode: .avoid, status: .paused)
        let resolved = limitation(region: .knee, mode: .avoid, status: .resolved)
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: [paused, resolved]) == .none)
    }

    @Test func m15_avoidBeatsModifyAndRegionsStaySorted() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let result = LimitationExerciseMatcher.match(
            exercise: squat,
            limitations: [
                limitation(region: .knee, mode: .modifyCapLoad),
                limitation(region: .hip, mode: .avoid)
            ]
        )
        #expect(result == .avoid(regions: [.hip, .knee]))
    }

    @Test func m16_patternRefinementLimitsRegionRulesButNotExplicitExclusions() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let refined = limitation(
            region: .knee,
            mode: .avoid,
            movementPatterns: [.hinge]
        )
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: [refined]) == .none)

        let explicit = limitation(
            region: .knee,
            mode: .avoid,
            movementPatterns: [.hinge],
            excludedExerciseIDs: [squat.id]
        )
        #expect(LimitationExerciseMatcher.match(exercise: squat, limitations: [explicit]) == .avoid(regions: [.knee]))
    }

    @Test func m17_displayNameAndNormalizationCanFlagAMatch() {
        let custom = Exercise(
            id: UUID(),
            name: "Custom Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let shoulder = [limitation(region: .shoulder, mode: .avoid)]
        #expect(LimitationExerciseMatcher.match(exercise: custom, limitations: shoulder) == .avoid(regions: [.shoulder]))

        let renamed = Exercise(
            id: UUID(),
            name: "Hotel Lift",
            description: "",
            targetedMuscles: [.other],
            exerciseRole: .accessory,
            movementPattern: nil
        )
        let wrist = [limitation(region: .wrist, mode: .avoid)]
        #expect(
            LimitationExerciseMatcher.match(
                exercise: renamed,
                displayName: "Fármer-Carry",
                limitations: wrist
            ) == .avoid(regions: [.wrist])
        )
        #expect(LimitationExerciseMatcher.normalize("Pull-Up (Wide)") == "pull up wide")
    }

    @Test func catalogFalsePositivesStayUnflagged() {
        let calf = catalogExercise("Standing Calf Raise")
        let seatedCalf = catalogExercise("Seated Calf Raise")
        let legCurl = catalogExercise("Lying Leg Curl")
        let shrug = catalogExercise("Barbell Shrug")
        let pushPress = catalogExercise("Barbell Push Press")
        #expect(LimitationExerciseMatcher.match(exercise: calf, limitations: [limitation(region: .knee, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: seatedCalf, limitations: [limitation(region: .knee, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: legCurl, limitations: [limitation(region: .elbow, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: legCurl, limitations: [limitation(region: .wrist, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: shrug, limitations: [limitation(region: .hip, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: shrug, limitations: [limitation(region: .lowerBack, mode: .avoid)]) == .none)
        #expect(LimitationExerciseMatcher.match(exercise: pushPress, limitations: [limitation(region: .knee, mode: .avoid)]) == .none)
    }

    @Test func pluralCustomNamesMatchSingularKeywords() {
        let lunges = Exercise(
            id: UUID(),
            name: "Reverse Lunges",
            description: "",
            targetedMuscles: [.other],
            exerciseRole: .accessory,
            movementPattern: nil
        )
        let curls = Exercise(
            id: UUID(),
            name: "Bicep Curls",
            description: "",
            targetedMuscles: [.other],
            exerciseRole: .isolation,
            movementPattern: nil
        )
        #expect(
            LimitationExerciseMatcher.match(
                exercise: lunges,
                limitations: [limitation(region: .knee, mode: .avoid)]
            ) == .avoid(regions: [.knee])
        )
        #expect(
            LimitationExerciseMatcher.match(
                exercise: curls,
                limitations: [limitation(region: .elbow, mode: .avoid)]
            ) == .avoid(regions: [.elbow])
        )
    }

    @Test func m18_builtInCatalogSweepIsDeterministicAndDoesNotCrash() {
        let catalog = StrengthExerciseSeed.allExercises()
        #expect(!catalog.isEmpty)
        for region in LimitationBodyRegion.allCases {
            let limitations = [limitation(region: region, mode: .avoid)]
            for exercise in catalog {
                let first = LimitationExerciseMatcher.match(exercise: exercise, limitations: limitations)
                let second = LimitationExerciseMatcher.match(exercise: exercise, limitations: limitations)
                #expect(first == second)
                _ = LimitationExerciseMatcher.inferredPattern(for: exercise)
            }
        }
    }

    private func catalogExercise(_ name: String) -> Exercise {
        guard let exercise = StrengthExerciseSeed.allExercises().first(where: { $0.name == name }) else {
            Issue.record("Missing built-in exercise \(name)")
            return Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.other])
        }
        return exercise
    }

    private func limitation(
        region: LimitationBodyRegion,
        mode: LimitationMode,
        movementPatterns: [MovementPattern] = [],
        excludedExerciseIDs: [UUID] = [],
        excludedExerciseNames: [String] = [],
        allowedExerciseIDs: [UUID] = [],
        status: LimitationStatus = .active
    ) -> TrainingLimitation {
        TrainingLimitation(
            region: region,
            movementPatterns: movementPatterns,
            mode: mode,
            excludedExerciseIDs: excludedExerciseIDs,
            excludedExerciseNames: excludedExerciseNames,
            allowedExerciseIDs: allowedExerciseIDs,
            status: status
        )
    }
}
