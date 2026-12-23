//
//  HomeWorkoutsLibraryPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeWorkoutsLibraryPresentationTests {
    @Test func populatedLibrary_usesSwipeHintInHeader() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 3,
                showsPreviewOnly: false,
                previewCount: 6,
                isSearching: false
            ) == HomeWorkoutsLibraryPresentation.swipeHint
        )
    }

    @Test func emptyLibrary_usesEmptyCaption() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 0,
                showsPreviewOnly: false,
                previewCount: 6,
                isSearching: false
            ) == HomeWorkoutsLibraryPresentation.emptyCaption
        )
    }

    @Test func previewOnly_explainsTruncatedList() {
        let caption = HomeWorkoutsLibraryPresentation.headerCaption(
            workoutCount: 10,
            showsPreviewOnly: true,
            previewCount: 6,
            isSearching: false
        )
        #expect(caption == "Showing the first 6 in your list order. Open All workouts for the full library.")
    }

    @Test func searching_hidesSwipeHint() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 3,
                showsPreviewOnly: false,
                previewCount: 6,
                isSearching: true
            ) == nil
        )
    }

    @Test func searchLivesInYourWorkoutsSection() {
        #expect(HomeWorkoutsLibraryPresentation.searchPlacement == .workoutsLibrarySection)
        #expect(HomeWorkoutsLibraryPresentation.searchPrompt == "Search workouts")
        #expect(HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: 4))
        #expect(!HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: 0))
    }

    @Test func emptyLibrary_hidesSearchControlSoExpandedSearchCannotStick() {
        #expect(HomeWorkoutsLibraryPresentation.showsSearchControl(workoutCount: 0) == false)
    }

    @Test func emptyQuery_keepsLibraryListWithoutEmptySearchMessage() {
        #expect(
            HomeWorkoutsLibraryPresentation.searchListState(query: "", matchCount: 4) == .idle
        )
        #expect(
            HomeWorkoutsLibraryPresentation.searchListState(query: "   ", matchCount: 0) == .idle
        )
    }

    @Test func matchingQuery_keepsFilteredRows() {
        #expect(
            HomeWorkoutsLibraryPresentation.searchListState(query: "Push", matchCount: 2) == .matches
        )
    }

    @Test func unmatchedQuery_showsMutedEmptySearchMessage() {
        let state = HomeWorkoutsLibraryPresentation.searchListState(
            query: "  Zercher  ",
            matchCount: 0
        )
        #expect(state == .empty(message: "No workouts match \"Zercher\""))
        #expect(
            HomeWorkoutsLibraryPresentation.emptySearchMessage(query: "Zercher")
                == "No workouts match \"Zercher\""
        )
    }
}
