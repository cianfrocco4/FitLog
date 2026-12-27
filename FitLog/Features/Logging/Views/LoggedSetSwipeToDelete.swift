//
//  LoggedSetSwipeToDelete.swift
//  FitLog
//
//  Trailing swipe-to-delete for logged set rows nested in a List VStack,
//  where native List swipeActions cannot attach to each inner row.
//

import SwiftUI

struct LoggedSetSwipeToDelete<Content: View>: View {
    let deleteLabel: String
    let onDelete: () -> Void
    @ViewBuilder var content: () -> Content

    @State private var offset: CGFloat = 0
    @State private var isRevealed = false

    private let revealWidth: CGFloat = 76
    private let fullSwipeThreshold: CGFloat = 120

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(role: .destructive, action: commitDelete) {
                Text("Delete")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.onBrightFill)
                    .frame(width: revealWidth)
                    .frame(maxHeight: .infinity)
                    .carbideTapTarget()
                    .background(FitlogPalette.destructive)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(deleteLabel)
            .accessibilityHint("Removes this set. Undo is available briefly afterward.")
            .opacity(offset < 0 ? 1 : 0)

            content()
                .background(FitlogPalette.canvas)
                .offset(x: offset)
                .simultaneousGesture(swipeGesture)
        }
        .clipped()
        .accessibilityAction(named: "Delete", commitDelete)
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onChanged { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard abs(horizontal) > abs(vertical) else { return }
                if horizontal < 0 {
                    offset = max(horizontal, -fullSwipeThreshold - 24)
                } else if isRevealed {
                    offset = min(0, -revealWidth + horizontal)
                }
            }
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard abs(horizontal) > abs(vertical) else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        offset = isRevealed ? -revealWidth : 0
                    }
                    return
                }
                if horizontal <= -fullSwipeThreshold {
                    commitDelete()
                    return
                }
                if horizontal <= -revealWidth / 2 {
                    withAnimation(.easeOut(duration: 0.18)) {
                        offset = -revealWidth
                        isRevealed = true
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        offset = 0
                        isRevealed = false
                    }
                }
            }
    }

    private func commitDelete() {
        offset = 0
        isRevealed = false
        onDelete()
    }
}
