//
//  ActiveWorkoutExerciseMenuPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutExerciseMenuPresentationTests {
    @Test func conciseMenu_exposesAtMostSevenItemsWithoutDuplicateSuperset() {
        let presentation = ActiveWorkoutExerciseMenuPresentation.make(
            exerciseName: "Barbell Bench Press",
            isCompleted: false
        )

        #expect(presentation.actions.count <= 7)
        #expect(presentation.actions.count <= presentation.maximumTopLevelItems)
        #expect(presentation.maximumTopLevelItems == 7)
        #expect(presentation.actions == ActiveWorkoutExerciseMenuPresentation.requiredActions)
        #expect(presentation.title(for: .swap) == "Swap")
        #expect(presentation.title(for: .skip) == "Skip")
        #expect(presentation.title(for: .repeatLast) == "Repeat last")
        #expect(presentation.title(for: .warmup) == "Warm-up")
        #expect(presentation.title(for: .superset) == "Superset")
        #expect(presentation.title(for: .rest) == "Rest")
        #expect(presentation.title(for: .exerciseOptions) == "Exercise options")
        #expect(!presentation.hasDuplicateSupersetEntries)
        #expect(presentation.actions.filter { $0 == .superset }.count == 1)
        #expect(!presentation.actions.map(\.title).contains("Add to superset round"))
        #expect(presentation.overflowAccessibilityLabel == "More actions for Barbell Bench Press")
        #expect(presentation.hitTarget == 44)
    }

    @Test func exerciseOverflowSource_omitsDuplicateSupersetRoundEntries() throws {
        guard let source = try sourceFile("FitLog/Features/ActiveWorkout/Views/WorkoutExerciseActionsBar.swift") else {
            return
        }
        #expect(!source.contains("Add to superset round"))
        #expect(!source.contains("Remove from superset round"))
        #expect(source.contains("Exercise options"))
        let buttonCount = source.components(separatedBy: "Button(").count - 1
        #expect(buttonCount <= 7)
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
