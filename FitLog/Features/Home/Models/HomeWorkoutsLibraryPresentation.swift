//
//  HomeWorkoutsLibraryPresentation.swift
//  FitLog
//
//  Copy for the Home workout-library header. Captions live in the header so
//  they cannot collide with a sticky section title on iOS 26 plain lists.
//

import Foundation

enum HomeWorkoutsLibraryPresentation {
    static let title = "Your workouts"
    static let swipeHint = "Swipe right on a row to start quickly."
    static let emptyCaption = "Workouts you create appear here and in Plan."
    static let searchPrompt = "Search workouts"
    static let searchAccessibilityLabel = "Search workouts"
    static let searchAccessibilityHint = "Filters the workout library on Home"
    static let emptySearchAccessibilityIdentifier = "home.workouts.emptySearch"

    enum SearchListState: Equatable, Sendable {
        case idle
        case matches
        case empty(message: String)
    }

    static var searchPlacement: HomeWorkoutSearchPlacement {
        HomeDashboardLayoutPolicy.workoutSearchPlacement
    }

    static func showsSearchControl(workoutCount: Int) -> Bool {
        workoutCount > 0 && searchPlacement == .workoutsLibrarySection
    }

    static func headerCaption(
        workoutCount: Int,
        showsPreviewOnly: Bool,
        previewCount: Int,
        isSearching: Bool
    ) -> String? {
        if workoutCount == 0 {
            return emptyCaption
        }
        if showsPreviewOnly {
            return "Showing the first \(previewCount) in your list order. Open All workouts for the full library."
        }
        if isSearching {
            return nil
        }
        return swipeHint
    }

    static func trimmedSearchQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func emptySearchMessage(query: String) -> String {
        "No workouts match \"\(trimmedSearchQuery(query))\""
    }

    /// Empty query keeps the library list. A non-empty query with zero matches
    /// shows the muted empty-state message instead of a blank list.
    static func searchListState(query: String, matchCount: Int) -> SearchListState {
        let trimmed = trimmedSearchQuery(query)
        if trimmed.isEmpty { return .idle }
        if matchCount == 0 {
            return .empty(message: emptySearchMessage(query: trimmed))
        }
        return .matches
    }
}
