//
//  LastSessionExerciseReviewPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct LastSessionExerciseReviewPresentationTests {
    @Test func compactLine_joinsTitleSetCountAndTopSet() {
        let presentation = LastSessionExerciseReviewPresentation.make(
            relativeTitle: "Last time · yesterday",
            setCount: 3,
            topSetSummary: "185 lb × 8 reps"
        )

        #expect(presentation.isVisible)
        #expect(presentation.compactLine == "Last time · yesterday · 3 sets · 185 lb × 8 reps")
        #expect(presentation.compactLine?.contains("\n") != true)
    }

    @Test func emptyHistory_isOmitted() {
        let missing = LastSessionExerciseReviewPresentation.make(
            relativeTitle: "Last time · yesterday",
            setCount: 0,
            topSetSummary: "185 lb × 8 reps"
        )
        #expect(missing == .omitted)
        #expect(!missing.isVisible)
        #expect(missing.compactLine == nil)
    }

    @Test func singleSet_usesSingularCopy() {
        let presentation = LastSessionExerciseReviewPresentation.make(
            relativeTitle: "Last time · today",
            setCount: 1,
            topSetSummary: nil
        )
        #expect(presentation.compactLine == "Last time · today · 1 set")
    }
}
