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
}
