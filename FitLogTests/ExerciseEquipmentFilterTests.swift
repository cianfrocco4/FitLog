//
//  ExerciseEquipmentFilterTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ExerciseEquipmentFilterTests {

    @Test func allChip_matchesEveryExercise() {
        #expect(ExerciseEquipmentFilter.matches(barbellBench, chip: .all))
        #expect(ExerciseEquipmentFilter.matches(dumbbellPress, chip: .all))
        #expect(ExerciseEquipmentFilter.matches(pullUp, chip: .all))
    }

    @Test func barbellChip_matchesBarbellBench() {
        #expect(ExerciseEquipmentFilter.matches(barbellBench, chip: .barbell))
        #expect(!ExerciseEquipmentFilter.matches(dumbbellPress, chip: .barbell))
        #expect(!ExerciseEquipmentFilter.matches(cableRow, chip: .barbell))
    }

    @Test func dumbbellChip_matchesDumbbellPress() {
        #expect(ExerciseEquipmentFilter.matches(dumbbellPress, chip: .dumbbell))
        #expect(!ExerciseEquipmentFilter.matches(barbellBench, chip: .dumbbell))
    }

    @Test func cableChip_matchesCableRow() {
        #expect(ExerciseEquipmentFilter.matches(cableRow, chip: .cable))
        #expect(!ExerciseEquipmentFilter.matches(machinePress, chip: .cable))
    }

    @Test func machineChip_matchesLegPress() {
        #expect(ExerciseEquipmentFilter.matches(machinePress, chip: .machine))
        #expect(!ExerciseEquipmentFilter.matches(kettlebellSwing, chip: .machine))
    }

    @Test func kettlebellChip_matchesUpcomingLibraryName() {
        #expect(ExerciseEquipmentFilter.matches(kettlebellSwing, chip: .kettlebell))
        #expect(!ExerciseEquipmentFilter.matches(barbellBench, chip: .kettlebell))
    }

    @Test func bodyweightChip_matchesPullUp() {
        #expect(ExerciseEquipmentFilter.matches(pullUp, chip: .bodyweight))
        #expect(!ExerciseEquipmentFilter.matches(barbellBench, chip: .bodyweight))
    }

    @Test func matching_isCaseInsensitiveAndNormalizesPunctuation() {
        let mixed = Exercise(
            id: UUID(),
            name: "KETTLEBELL Goblet-Squat",
            description: "DB optional",
            targetedMuscles: [.quads]
        )
        #expect(ExerciseEquipmentFilter.matches(mixed, chip: .kettlebell))

        let cable = Exercise(
            id: UUID(),
            name: "Face Pull",
            description: "CABLE rear delt",
            targetedMuscles: [.rearDelts]
        )
        #expect(ExerciseEquipmentFilter.matches(cable, chip: .cable))
    }

    @Test func combinedFilters_useAndLogicWithSearchAndMuscle() {
        #expect(
            ExerciseEquipmentFilter.matches(
                dumbbellPress,
                chip: .dumbbell,
                searchQuery: "press",
                resolvedDisplayName: dumbbellPress.name,
                muscleGroup: .chest
            )
        )
        #expect(
            !ExerciseEquipmentFilter.matches(
                dumbbellPress,
                chip: .barbell,
                searchQuery: "press",
                resolvedDisplayName: dumbbellPress.name,
                muscleGroup: .chest
            )
        )
        #expect(
            !ExerciseEquipmentFilter.matches(
                dumbbellPress,
                chip: .dumbbell,
                searchQuery: "squat",
                resolvedDisplayName: dumbbellPress.name,
                muscleGroup: .chest
            )
        )
        #expect(
            !ExerciseEquipmentFilter.matches(
                dumbbellPress,
                chip: .dumbbell,
                searchQuery: "press",
                resolvedDisplayName: dumbbellPress.name,
                muscleGroup: .quads
            )
        )
    }

    @Test func ezBar_normalizesToBarbell() {
        let curl = Exercise(
            id: UUID(),
            name: "EZ-Bar Curl",
            description: "EZ-bar bicep curl",
            targetedMuscles: [.biceps]
        )
        #expect(ExerciseEquipmentFilter.matches(curl, chip: .barbell))
    }

    @Test func catalog_matchesPunctuatedBuiltInNames() {
        let closeGrip = Exercise(
            id: UUID(),
            name: "Close-Grip Bench Press",
            description: "Triceps-focused bench",
            targetedMuscles: [.triceps, .chest]
        )
        let lowBar = Exercise(
            id: UUID(),
            name: "Low-Bar Back Squat",
            description: "Powerlifting-style squat",
            targetedMuscles: [.glutes, .quads]
        )
        let pulldown = Exercise(
            id: UUID(),
            name: "Lat Pulldown (Neutral Grip)",
            description: "Neutral or V-bar pulldown",
            targetedMuscles: [.lats, .biceps]
        )
        #expect(ExerciseEquipmentFilter.matches(closeGrip, chip: .barbell))
        #expect(ExerciseEquipmentFilter.matches(lowBar, chip: .barbell))
        #expect(ExerciseEquipmentFilter.matches(pulldown, chip: .cable))
        #expect(ExerciseEquipmentFilter.matches(pullUp, chip: .bodyweight))
    }

    private var barbellBench: Exercise {
        Exercise(id: UUID(), name: "Barbell Bench Press", description: "Flat barbell bench press", targetedMuscles: [.chest, .triceps])
    }

    private var dumbbellPress: Exercise {
        Exercise(id: UUID(), name: "Dumbbell Bench Press", description: "Flat dumbbell press", targetedMuscles: [.chest, .triceps])
    }

    private var cableRow: Exercise {
        Exercise(id: UUID(), name: "Seated Cable Row", description: "Mid-back cable row", targetedMuscles: [.midBack])
    }

    private var machinePress: Exercise {
        Exercise(id: UUID(), name: "Leg Press", description: "45° or horizontal leg press", targetedMuscles: [.quads, .glutes])
    }

    private var kettlebellSwing: Exercise {
        Exercise(id: UUID(), name: "Kettlebell Swing", description: "Hip-hinge kettlebell swing", targetedMuscles: [.glutes, .hamstrings])
    }

    private var pullUp: Exercise {
        Exercise(id: UUID(), name: "Pull-Up", description: "Strict wide-grip pull-up", targetedMuscles: [.lats, .biceps])
    }
}
