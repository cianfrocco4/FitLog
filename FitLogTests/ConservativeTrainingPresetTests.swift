//
//  ConservativeTrainingPresetTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct ConservativeTrainingPresetTests {
    @Test func defaultStateIsOffAndHasZeroEffect() {
        let store = InMemoryConservativeTrainingPresetStore()
        let model = ConservativeTrainingPresetModel(store: store)
        #expect(model.kind == .off)
        #expect(model.isActive == false)
        #expect(store.loadEnvelope().kind == .off)

        let bench = exercise(named: "Barbell Bench Press", muscles: [.chest, .triceps])
        #expect(
            ConservativeTrainingPresetMatcher.flag(exercise: bench, kind: model.kind) == nil
        )
        #expect(
            ConservativeTrainingPresetMatcher.suggestedAlternative(
                for: bench,
                library: StrengthExerciseSeed.allExercises(),
                kind: model.kind
            ) == nil
        )

        let recommendation = sampleRecommendation(weight: 135, rpe: 8.0, kind: .increaseLoad)
        let outcome = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: recommendation,
            kind: .off,
            lastTopWeightLb: 135,
            lastReps: 8,
            displayUnit: .pounds,
            exercise: bench
        )
        #expect(outcome.recommendation == recommendation)
        #expect(outcome.notice == nil)
        #expect(outcome.suppressBeatPrevious == false)
        #expect(outcome.didAutoApply == false)

        let ranked = LimitationSwapRanker.partition(
            candidates: [(bench, 80)],
            limitations: [],
            searchActive: false
        )
        let presetRanked = ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: ranked,
            kind: .off,
            library: [bench],
            baseline: bench
        )
        #expect(presetRanked.recommended.map(\.exercise.id) == ranked.recommended.map(\.exercise.id))
        #expect(presetRanked.presetFlagged.isEmpty)
    }

    @Test func pregnancyPresetAppliesConservativeTargetsAndCatalogSwaps() {
        let model = ConservativeTrainingPresetModel(store: InMemoryConservativeTrainingPresetStore())
        model.select(.pregnancyConservative)
        #expect(model.kind == .pregnancyConservative)
        #expect(model.isActive)

        let library = StrengthExerciseSeed.allExercises()
        let bench = library.first { $0.name == "Barbell Bench Press" }!
        let crunch = library.first { $0.name == "Cable Crunch" }!
        let squat = library.first { $0.name == "Back Squat (High Bar)" }!
        let swing = library.first { $0.name == "Kettlebell Swing" }!

        #expect(ConservativeTrainingPresetMatcher.flag(exercise: bench, kind: .pregnancyConservative) == .supineFlatPress)
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: crunch, kind: .pregnancyConservative) == .loadedCrunch)
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: squat, kind: .pregnancyConservative) == .maximalBraceLift)
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: swing, kind: .pregnancyConservative) == .highImpactPlyometric)

        let benchSwap = ConservativeTrainingPresetMatcher.suggestedAlternative(
            for: bench,
            library: library,
            kind: .pregnancyConservative
        )
        #expect(benchSwap?.name == "Incline Dumbbell Press")
        #expect(StrengthExerciseSeed.builtInNames.contains(benchSwap?.name ?? ""))

        let crunchSwap = ConservativeTrainingPresetMatcher.suggestedAlternative(
            for: crunch,
            library: library,
            kind: .pregnancyConservative
        )
        #expect(["Dead Bug", "Bird Dog", "Plank", "Cable Pallof Press"].contains(crunchSwap?.name ?? ""))

        let recommendation = sampleRecommendation(weight: 135, rpe: 8.5, kind: .increaseLoad)
        let outcome = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: recommendation,
            kind: .pregnancyConservative,
            lastTopWeightLb: 135,
            lastReps: 8,
            lastSets: 3,
            displayUnit: .pounds,
            exercise: bench,
            library: library
        )
        #expect(outcome.recommendation.kind == .maintain)
        #expect(outcome.recommendation.targetWeightLb < 135)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.recommendation.targetRIR >= 3.0)
        #expect(outcome.suppressIncreaseSuggestions)
        #expect(outcome.didAutoApply == false)
        #expect(outcome.notice?.suggestedAlternativeName == "Incline Dumbbell Press")
        #expect(outcome.recommendation.factors.contains { $0.summary.contains(ConservativeTrainingPresetCopy.disclaimer) })

        let incline = library.first { $0.name == "Incline Dumbbell Press" }!
        let limitation = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (incline, 70)],
            limitations: [],
            searchActive: false
        )
        let ranked = ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: limitation,
            kind: .pregnancyConservative,
            library: library,
            baseline: bench
        )
        #expect(ranked.presetFlagged.contains { $0.exercise.id == bench.id })
        #expect(ranked.recommended.contains { $0.exercise.id == incline.id })
        #expect(ranked.recommended.first?.exercise.id == incline.id)
    }

    @Test func woodchopIsNotFlaggedAsPlyometric() {
        let library = StrengthExerciseSeed.allExercises()
        let woodchop = library.first { $0.name == "Cable Woodchop" }!
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: woodchop, kind: .pregnancyConservative) == nil)
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: woodchop, kind: .postpartumEaseBackIn) == nil)

        let hop = Exercise(
            id: UUID(),
            name: "Lateral Hop",
            description: "Side hop",
            targetedMuscles: [.quads],
            exerciseRole: .accessory,
            movementPattern: .squat
        )
        #expect(ConservativeTrainingPresetMatcher.flag(exercise: hop, kind: .pregnancyConservative) == .highImpactPlyometric)
    }

    @Test func suggestedAlternativeSkipsLimitationAvoidedExercises() {
        let library = StrengthExerciseSeed.allExercises()
        let bench = library.first { $0.name == "Barbell Bench Press" }!
        let incline = library.first { $0.name == "Incline Dumbbell Press" }!
        let shoulderAvoid = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [incline.id],
            excludedExerciseNames: [incline.name]
        )
        let swap = ConservativeTrainingPresetMatcher.suggestedAlternative(
            for: bench,
            library: library,
            kind: .pregnancyConservative,
            limitations: [shoulderAvoid]
        )
        #expect(swap?.id != incline.id)
        #expect(swap != nil)
        if let swap {
            #expect(
                LimitationExerciseMatcher.match(exercise: swap, limitations: [shoulderAvoid]) != .avoid(regions: [.other])
            )
        }
    }

    @Test func flaggedPriorSubstitutionIsNotPinned() {
        let library = StrengthExerciseSeed.allExercises()
        let bench = library.first { $0.name == "Barbell Bench Press" }!
        let incline = library.first { $0.name == "Incline Dumbbell Press" }!
        let limitation = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (incline, 70)],
            limitations: [],
            searchActive: false,
            priorSubstitutionID: bench.id
        )
        #expect(limitation.shouldPinPriorSubstitution)

        let ranked = ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: limitation,
            kind: .pregnancyConservative,
            library: library,
            baseline: incline,
            priorSubstitutionID: bench.id
        )
        #expect(ranked.shouldPinPriorSubstitution == false)
        #expect(ranked.presetFlagged.contains { $0.exercise.id == bench.id })
    }

    @Test func postpartumPresetAppliesEaseBackTargets() {
        let library = StrengthExerciseSeed.allExercises()
        let bench = library.first { $0.name == "Barbell Bench Press" }!
        let recommendation = sampleRecommendation(weight: 100, rpe: 8.0, kind: .increaseLoad)
        let outcome = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: recommendation,
            kind: .postpartumEaseBackIn,
            lastTopWeightLb: 100,
            lastReps: 10,
            displayUnit: .pounds,
            exercise: bench,
            library: library
        )
        #expect(outcome.recommendation.targetWeightLb < 100)
        #expect(outcome.recommendation.targetWeightLb <= 90.000_1)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.notice != nil)
        #expect(ConservativeTrainingPresetKind.postpartumEaseBackIn.loadMultiplier == 0.90)
    }

    @Test func turningPresetOffRestoresPriorBehavior() {
        let store = InMemoryConservativeTrainingPresetStore()
        let model = ConservativeTrainingPresetModel(store: store)
        let library = StrengthExerciseSeed.allExercises()
        let bench = library.first { $0.name == "Barbell Bench Press" }!
        let recommendation = sampleRecommendation(weight: 135, rpe: 8.0, kind: .increaseLoad)

        model.select(.pregnancyConservative)
        let active = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: recommendation,
            kind: model.kind,
            lastTopWeightLb: 135,
            lastReps: 8,
            displayUnit: .pounds,
            exercise: bench,
            library: library
        )
        #expect(active.recommendation != recommendation)

        model.turnOff()
        #expect(model.kind == .off)
        #expect(store.loadEnvelope().kind == .off)
        #expect(store.loadEnvelope().activatedAt == nil)

        let restored = ConservativeTrainingPresetOverloadAdjuster.apply(
            recommendation: recommendation,
            kind: model.kind,
            lastTopWeightLb: 135,
            lastReps: 8,
            displayUnit: .pounds,
            exercise: bench,
            library: library
        )
        #expect(restored.recommendation == recommendation)
        #expect(restored.notice == nil)
        #expect(
            ConservativeTrainingPresetMatcher.flag(exercise: bench, kind: model.kind) == nil
        )

        let ranked = LimitationSwapRanker.partition(
            candidates: [(bench, 80)],
            limitations: [],
            searchActive: false
        )
        let presetRanked = ConservativeTrainingPresetSwapRanker.apply(
            limitationResult: ranked,
            kind: model.kind,
            library: library,
            baseline: bench
        )
        #expect(presetRanked.presetFlagged.isEmpty)
        #expect(presetRanked.recommended.map(\.exercise.id) == [bench.id])
    }

    @Test func disclaimerIsPresentAndCopyAvoidsMedicalClaims() {
        #expect(
            ConservativeTrainingPresetCopy.disclaimer
                == "General fitness guidance only — not medical advice. Consult your clinician before starting or changing exercise during pregnancy or postpartum."
        )
        for text in ConservativeTrainingPresetCopy.allCopy {
            assertNonMedicalCopy(text)
        }
        assertNonMedicalCopy(ConservativeTrainingPresetCopy.disclaimer)
        #expect(ConservativeTrainingPresetCopy.disclaimer.localizedCaseInsensitiveContains("not medical advice"))
        #expect(ConservativeTrainingPresetCopy.disclaimer.localizedCaseInsensitiveContains("Consult your clinician"))
    }

    @Test func presetBadgeAndDisclaimerMeetContrastInLightAndDark() {
        #expect(ConservativeTrainingPresetContrast.minimumContrastRatio == 4.5)
        let floor = ConservativeTrainingPresetContrast.minimumContrastRatio

        let lightPrimary = RGB(11, 15, 20)
        let darkPrimary = RGB(243, 246, 250)
        let lightSecondary = RGB(71, 84, 102)
        let darkSecondary = RGB(142, 155, 174)
        let lightCaution = RGB(180, 83, 9)
        let darkCaution = RGB(245, 158, 11)
        let lightCanvas = RGB(241, 244, 247)
        let lightCard = RGB(255, 255, 255)
        let darkCanvas = RGB(11, 15, 20)
        let darkCard = RGB(21, 27, 35)

        #expect(contrastRatio(lightPrimary, composite(lightCaution, over: lightCanvas, opacity: 0.16)) >= floor)
        #expect(contrastRatio(lightPrimary, composite(lightCaution, over: lightCard, opacity: 0.16)) >= floor)
        #expect(contrastRatio(darkPrimary, composite(darkCaution, over: darkCanvas, opacity: 0.16)) >= floor)
        #expect(contrastRatio(darkPrimary, composite(darkCaution, over: darkCard, opacity: 0.16)) >= floor)

        #expect(contrastRatio(lightSecondary, lightCanvas) >= floor)
        #expect(contrastRatio(lightSecondary, lightCard) >= floor)
        #expect(contrastRatio(darkSecondary, darkCanvas) >= floor)
        #expect(contrastRatio(darkSecondary, darkCard) >= floor)

        #expect(contrastRatio(lightCaution, lightCanvas) >= floor)
        #expect(contrastRatio(lightCaution, lightCard) >= floor)
        #expect(contrastRatio(darkCaution, darkCanvas) >= floor)
        #expect(contrastRatio(darkCaution, darkCard) >= floor)
    }

    @Test func corruptStoreReturnsOff() throws {
        let suite = "fitlog.tests.conservativePreset.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(Data("not-json".utf8), forKey: UserDefaultsConservativeTrainingPresetStore.storageKey)
        let store = UserDefaultsConservativeTrainingPresetStore(defaults: defaults)
        #expect(store.loadEnvelope().kind == .off)
        defaults.removePersistentDomain(forName: suite)
    }

    private func sampleRecommendation(
        weight: Double,
        rpe: Double,
        kind: AdaptiveOverloadKind
    ) -> AdaptiveOverloadRecommendation {
        AdaptiveOverloadRecommendation(
            kind: kind,
            targetWeightLb: weight,
            targetReps: 8,
            targetSets: 3,
            targetRPE: rpe,
            headline: "Ready to add load and reset reps.",
            factors: [AdaptiveFactor(source: .performance, summary: "Hit top of rep range")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
    }

    private func exercise(named name: String, muscles: [MuscleGroup]) -> Exercise {
        Exercise(
            id: UUID(),
            name: name,
            description: name,
            targetedMuscles: muscles,
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
    }

    private func assertNonMedicalCopy(_ text: String) {
        let lowered = text.lowercased()
        #expect(!lowered.contains("diagnose"))
        #expect(!lowered.contains("treat"))
        #expect(!lowered.contains("medically safe"))
        #expect(!lowered.contains("guaranteed safe"))
        #expect(!lowered.contains("doctor-approved"))
        if lowered.contains("medical advice") {
            #expect(lowered.contains("not medical advice"))
        }
    }
}

private struct RGB {
    let r: Double
    let g: Double
    let b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r / 255
        self.g = g / 255
        self.b = b / 255
    }
}

private func composite(_ foreground: RGB, over background: RGB, opacity: Double) -> RGB {
    RGB(
        (foreground.r * opacity + background.r * (1 - opacity)) * 255,
        (foreground.g * opacity + background.g * (1 - opacity)) * 255,
        (foreground.b * opacity + background.b * (1 - opacity)) * 255
    )
}

private func linearized(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
}

private func relativeLuminance(_ color: RGB) -> Double {
    0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
}

private func contrastRatio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(relativeLuminance(first), relativeLuminance(second))
    let darker = min(relativeLuminance(first), relativeLuminance(second))
    return (lighter + 0.05) / (darker + 0.05)
}
