//
//  LoggedSetSwipeToDelete.swift
//  FitLog
//
//  Native List swipe-to-delete for a logged set row. A custom DragGesture
//  inside the workout List fights vertical scrolling on iOS 26 and can leave
//  the collection view unable to idle after a swipe.
//

import SwiftUI

extension View {
    /// Trailing full-swipe delete for a logged set that is itself a List row.
    func loggedSetSwipeToDelete(
        label: String,
        onDelete: @escaping () -> Void
    ) -> some View {
        swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: onDelete) {
                Text("Delete")
            }
            .accessibilityLabel(label)
            .accessibilityHint("Removes this set. Undo is available briefly afterward.")
        }
        .accessibilityAction(named: "Delete", onDelete)
    }
}
