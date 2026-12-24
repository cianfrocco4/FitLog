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

        let firstFocusRequest = search.consumePendingAutoFocus()
        #expect(firstFocusRequest)
        #expect(search.pendingAutoFocus == false)

        let secondFocusRequest = search.consumePendingAutoFocus()
        #expect(secondFocusRequest == false)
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

        let focusAfterClose = search.consumePendingAutoFocus()
        #expect(focusAfterClose == false)
    }

    @Test func remountAfterManualKeyboardDismiss_doesNotReRequestFocus() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        let firstFocusRequest = search.consumePendingAutoFocus()
        #expect(firstFocusRequest)

        #expect(search.isExpanded)
        let remountFocusRequest = search.consumePendingAutoFocus()
        #expect(remountFocusRequest == false)
    }

    @Test func emptyLibrary_collapsesSearchAndClearsQuery() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        search.query = "Zercher"

        search.collapseBecauseLibraryIsEmpty()

        #expect(search == .collapsed)
    }

    @Test func trimmedQuery_ignoresSurroundingWhitespace() {
        var search = HomeWorkoutSearchPresentation.collapsed
        search.tapSearchControl()
        search.query = "  Push  "
        #expect(search.trimmedQuery == "Push")
    }
}
