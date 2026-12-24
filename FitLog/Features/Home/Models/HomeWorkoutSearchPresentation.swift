//
//  HomeWorkoutSearchPresentation.swift
//  FitLog
//
//  Expand / collapse / auto-focus rules for the Home "Your workouts" search.
//

import Foundation

struct HomeWorkoutSearchPresentation: Equatable, Sendable {
    var isExpanded: Bool
    var query: String
    /// True after the search icon opens the field, until the mounted field consumes it.
    var pendingAutoFocus: Bool

    static let collapsed = HomeWorkoutSearchPresentation(
        isExpanded: false,
        query: "",
        pendingAutoFocus: false
    )

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Magnifying glass opens search and requests 1-tap focus. X closes, clears, and drops focus.
    mutating func tapSearchControl() {
        if isExpanded {
            close()
        } else {
            isExpanded = true
            pendingAutoFocus = true
        }
    }

    mutating func close() {
        isExpanded = false
        query = ""
        pendingAutoFocus = false
    }

    mutating func collapseBecauseLibraryIsEmpty() {
        close()
    }

    /// Returns whether the newly mounted field should take keyboard focus.
    /// Clears the pending flag so a later remount cannot steal focus after the user dismissed the keyboard.
    mutating func consumePendingAutoFocus() -> Bool {
        guard isExpanded, pendingAutoFocus else { return false }
        pendingAutoFocus = false
        return true
    }
}
