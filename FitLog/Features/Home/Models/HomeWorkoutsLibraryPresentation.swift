//
//  HomeWorkoutsLibraryPresentation.swift
//  FitLog
//
//  Copy and list-cap rules for the Home workout-library header. Captions live
//  in the header so they cannot collide with a sticky section title on iOS 26.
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
    static let seeAllTitle = "See all"
    static let showLessTitle = "Show less"
    static let seeAllAccessibilityIdentifier = "fitlog.home.workoutsSeeAll"
    /// Collapsed Home shows a short pinned/recent preview.
    static let defaultVisibleRowCap = 4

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

    /// Recent library ids lead, then the remaining library order. Duplicates drop.
    static func pinnedRecentOrder(libraryIDs: [UUID], recentIDs: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        var ordered: [UUID] = []
        for id in recentIDs where libraryIDs.contains(id) {
            if seen.insert(id).inserted {
                ordered.append(id)
            }
        }
        for id in libraryIDs where seen.insert(id).inserted {
            ordered.append(id)
        }
        return ordered
    }

    static func showsSeeAllToggle(workoutCount: Int, isSearching: Bool) -> Bool {
        !isSearching && workoutCount > defaultVisibleRowCap
    }

    static func isCollapsedPreview(
        workoutCount: Int,
        isSearching: Bool,
        isExpanded: Bool
    ) -> Bool {
        showsSeeAllToggle(workoutCount: workoutCount, isSearching: isSearching) && !isExpanded
    }

    static func visibleWorkoutIDs(
        libraryIDs: [UUID],
        recentIDs: [UUID],
        matchingIDs: [UUID]?,
        isSearching: Bool,
        isExpanded: Bool
    ) -> [UUID] {
        if isSearching {
            return matchingIDs ?? []
        }
        if isExpanded || libraryIDs.count <= defaultVisibleRowCap {
            return libraryIDs
        }
        let ordered = pinnedRecentOrder(libraryIDs: libraryIDs, recentIDs: recentIDs)
        return Array(ordered.prefix(defaultVisibleRowCap))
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
            return "Showing \(previewCount) recent workouts. See all for the full library."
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
