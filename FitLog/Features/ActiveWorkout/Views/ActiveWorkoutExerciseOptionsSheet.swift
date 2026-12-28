//
//  ActiveWorkoutExerciseOptionsSheet.swift
//  FitLog
//
//  Native half-sheet for deeper per-exercise configuration that no longer
//  fits in the concise overflow menu.
//

import SwiftUI

struct ActiveWorkoutExerciseOptionsPresentation: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
}

struct ActiveWorkoutExerciseOptionsSheet: View {
    let exerciseName: String
    let isCompleted: Bool
    let isUnilateral: Bool
    let bodyweightMode: Bool
    let showsBodyweight: Bool
    let showsPlates: Bool
    let showsPlanSlot: Bool
    let showsEndSupersetRound: Bool
    let showsFocus: Bool
    var onDone: () -> Void
    var onUndoDone: () -> Void
    var onRest: () -> Void
    var onToggleBodyweight: () -> Void
    var onPlates: () -> Void
    var onNotes: () -> Void
    var onFullLog: () -> Void
    var onFocus: () -> Void
    var onToggleUnilateral: () -> Void
    var onChangePlanSlot: () -> Void
    var onEndSupersetRound: () -> Void
    var onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button(isCompleted ? "Undo done" : "Done") {
                    dismissThen(isCompleted ? onUndoDone : onDone)
                }
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityHint(
                    isCompleted
                        ? "Marks this exercise as not completed"
                        : "Finishes this exercise and opens the next one"
                )

                Button("Rest") { dismissThen(onRest) }
                    .foregroundStyle(FitlogPalette.primaryText)

                if showsBodyweight {
                    Button(bodyweightMode ? "Bodyweight on" : "Bodyweight") {
                        dismissThen(onToggleBodyweight)
                    }
                    .foregroundStyle(FitlogPalette.primaryText)
                }
                if showsPlates {
                    Button("Plates") { dismissThen(onPlates) }
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                Button("Notes") { dismissThen(onNotes) }
                    .foregroundStyle(FitlogPalette.primaryText)
                Button("Full log") { dismissThen(onFullLog) }
                    .foregroundStyle(FitlogPalette.primaryText)
                if showsFocus {
                    Button("Focus this exercise") { dismissThen(onFocus) }
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                Button(isUnilateral ? "Log both sides together" : "Log left and right separately") {
                    dismissThen(onToggleUnilateral)
                }
                .foregroundStyle(FitlogPalette.primaryText)
                if showsPlanSlot {
                    Button("Change the plan slot") { dismissThen(onChangePlanSlot) }
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                if showsEndSupersetRound {
                    Button("End superset round") { dismissThen(onEndSupersetRound) }
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                Button("Remove from workout", role: .destructive) {
                    dismissThen(onRemove)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FitlogPalette.canvas)
            .navigationTitle("Exercise options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityLabel("Exercise options for \(exerciseName)")
    }

    private func dismissThen(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.async(execute: action)
    }
}
