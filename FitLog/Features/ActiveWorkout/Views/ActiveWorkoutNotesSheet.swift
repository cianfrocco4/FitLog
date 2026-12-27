//
//  ActiveWorkoutNotesSheet.swift
//  FitLog
//

import SwiftUI

struct ActiveWorkoutNotesSheet: View {
    @Binding var notes: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TextField("Workout notes (optional)", text: $notes, axis: .vertical)
                .lineLimit(4...10)
                .carbideBody()
                .padding(CarbideSpacing.cardPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(FitlogPalette.canvas)
                .navigationTitle("Workout notes")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Done")
                                .carbideTapTarget()
                        }
                        .carbideToolbarTextButton()
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
