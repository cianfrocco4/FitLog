//
//  HomeWorkoutSearchPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeWorkoutSearchPresentationTests {
    @Test func tappingSearchIcon_expandsAndRequestsOneTapFocus() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()

        #expect(search.isExpanded)
        #expect(search.pendingAutoFocus)
        #expect(search.query.isEmpty)
        #expect(search.consumePendingAutoFocus())
        #expect(search.pendingAutoFocus == false)
        #expect(search.consumePendingAutoFocus() == false)
    }

    @Test func tappingClose_collapsesClearsQueryAndDropsPendingFocus() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        search.query = "Push"
        _ = search.consumePendingAutoFocus()

        search.tapSearchControl()

        #expect(search.isExpanded == false)
        #expect(search.query.isEmpty)
        #expect(search.pendingAutoFocus == false)
        #expect(search.consumePendingAutoFocus() == false)
    }

    @Test func remountAfterManualKeyboardDismiss_doesNotReRequestFocus() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        #expect(search.consumePendingAutoFocus())

        #expect(search.isExpanded)
        #expect(search.consumePendingAutoFocus() == false)
    }

    @Test func emptyLibrary_collapsesSearchAndClearsQuery() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        search.query = "Zercher"

        search.collapseBecauseLibraryIsEmpty()

        #expect(search == .collapsed)
    }

    @Test func trimmedQuery_ignores surroundingWhitespace() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        search.query = "  Push  "
        #expect(search.trimmedQuery == "Push")
    }
}
