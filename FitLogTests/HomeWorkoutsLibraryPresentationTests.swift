//
//  HomeWorkoutsLibraryPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeWorkoutsLibraryPresentationTests {
    @Test func populatedLibrary_usesSwipeHintInHeader() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 3,
                showsPreviewOnly: false,
                previewCount: 4,
                isSearching: false
            ) == HomeWorkoutsLibraryPresentation.swipeHint
        )
    }

    @Test func emptyLibrary_usesEmptyCaption() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 0,
                showsPreviewOnly: false,
                previewCount: 4,
                isSearching: false
            ) == HomeWorkoutsLibraryPresentation.emptyCaption
        )
    }

    @Test func previewOnly_explainsSeeAllCap() {
        let caption = HomeWorkoutsLibraryPresentation.headerCaption(
            workoutCount: 10,
            showsPreviewOnly: true,
            previewCount: 4,
            isSearching: false
        )
        #expect(caption == "Showing 4 recent workouts. See all for the full library.")
    }

    @Test func searching_hidesSwipeHint() {
        #expect(
            HomeWorkoutsLibraryPresentation.headerCaption(
                workoutCount: 3,
                showsPreviewOnly: false,
                previewCount: 4,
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

    @Test func collapsedHome_capsVisibleRowsAtFourAndOffersSeeAll() {
        let library = (0..<7).map { _ in UUID() }
        let recent = [library[5], library[1]]
        let visible = HomeWorkoutsLibraryPresentation.visibleWorkoutIDs(
            libraryIDs: library,
            recentIDs: recent,
            matchingIDs: nil,
            isSearching: false,
            isExpanded: false
        )

        #expect(HomeWorkoutsLibraryPresentation.defaultVisibleRowCap == 4)
        #expect(visible.count == 4)
        #expect(visible.prefix(2) == recent.prefix(2))
        #expect(
            HomeWorkoutsLibraryPresentation.showsSeeAllToggle(workoutCount: 7, isSearching: false)
        )
        #expect(
            HomeWorkoutsLibraryPresentation.isCollapsedPreview(
                workoutCount: 7,
                isSearching: false,
                isExpanded: false
            )
        )
    }

    @Test func seeAll_expandsToTheFullLibraryOrder() {
        let library = (0..<6).map { _ in UUID() }
        let visible = HomeWorkoutsLibraryPresentation.visibleWorkoutIDs(
            libraryIDs: library,
            recentIDs: [library[4]],
            matchingIDs: nil,
            isSearching: false,
            isExpanded: true
        )

        #expect(visible == library)
        #expect(
            HomeWorkoutsLibraryPresentation.isCollapsedPreview(
                workoutCount: 6,
                isSearching: false,
                isExpanded: true
            ) == false
        )
    }

    @Test func search_ignoresTheFourRowCapAndSeeAllToggle() {
        let library = (0..<6).map { _ in UUID() }
        let matches = [library[0], library[2], library[3], library[4], library[5]]
        let visible = HomeWorkoutsLibraryPresentation.visibleWorkoutIDs(
            libraryIDs: library,
            recentIDs: [library[5]],
            matchingIDs: matches,
            isSearching: true,
            isExpanded: false
        )

        #expect(visible == matches)
        #expect(
            HomeWorkoutsLibraryPresentation.showsSeeAllToggle(workoutCount: 6, isSearching: true) == false
        )
        #expect(
            HomeWorkoutsLibraryPresentation.searchListState(query: "Nope", matchCount: 0)
                == .empty(message: "No workouts match \"Nope\"")
        )
    }

    @Test func shortLibrary_showsEveryRowWithoutSeeAll() {
        let library = (0..<4).map { _ in UUID() }
        let visible = HomeWorkoutsLibraryPresentation.visibleWorkoutIDs(
            libraryIDs: library,
            recentIDs: [library[3]],
            matchingIDs: nil,
            isSearching: false,
            isExpanded: false
        )

        #expect(visible == library)
        #expect(
            HomeWorkoutsLibraryPresentation.showsSeeAllToggle(workoutCount: 4, isSearching: false) == false
        )
    }

    @Test func pinnedRecentOrder_leadsWithRecentThenLibraryRemainder() {
        let library = (0..<5).map { _ in UUID() }
        let ordered = HomeWorkoutsLibraryPresentation.pinnedRecentOrder(
            libraryIDs: library,
            recentIDs: [library[3], library[0], library[3]]
        )
        #expect(ordered == [library[3], library[0], library[1], library[2], library[4]])
    }
}
