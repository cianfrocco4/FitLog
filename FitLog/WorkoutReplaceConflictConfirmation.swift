//
//  WorkoutReplaceConflictConfirmation.swift
//  FitLog
//

import SwiftUI

struct WorkoutReplaceConflictConfirmation: ViewModifier {
    let currentVM: CurrentWorkoutSessionViewModel
    @Binding var pending: PendingWorkoutReplace?
    /// Called after the user confirms and the new workout has started (e.g. dismiss a sheet).
    var onAfterReplace: (() -> Void)?
    /// Called when the user cancels the dialog (not called after Continue).
    var onCancelReplace: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Active workout",
                isPresented: Binding(
                    get: { pending != nil },
                    set: { if !$0 { pending = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Continue", role: .destructive) {
                    if let p = pending {
                        if let resumed = p.resumedSession {
                            currentVM.stopThenApplyResumedSession(
                                resumed,
                                repeatsAsPrefill: p.repeatsAsPrefill
                            )
                        } else {
                            currentVM.stopThenStartWorkout(p.workout, sessionPlanOrigin: p.sessionPlanOrigin)
                        }
                    }
                    pending = nil
                    onAfterReplace?()
                }
                Button("Cancel", role: .cancel) {
                    pending = nil
                    onCancelReplace?()
                }
            } message: {
                if let p = pending {
                    Text(replaceConfirmationMessage(for: p))
                }
            }
    }

    /// Built outside the confirmation dialog’s `@ViewBuilder` so the suffix assignment is not treated as a view.
    private func replaceConfirmationMessage(for pending: PendingWorkoutReplace) -> String {
        let activeName = currentVM.currentSession?.workout.name ?? "your current workout"
        let suffix: String
        if pending.repeatsAsPrefill {
            suffix = " The new session copies that workout’s exercises and last sets so you can log them again. The history entry you repeated stays as it is."
        } else if pending.resumedSession != nil {
            suffix = " Your logged sets from that earlier session will be restored."
        } else {
            suffix = ""
        }
        return "“\(activeName)” is still in progress. Starting “\(pending.workout.name)” will complete that session and save it to your history.\(suffix)"
    }
}

extension View {
    func workoutReplaceConflictConfirmation(
        currentVM: CurrentWorkoutSessionViewModel,
        pending: Binding<PendingWorkoutReplace?>,
        onAfterReplace: (() -> Void)? = nil,
        onCancelReplace: (() -> Void)? = nil
    ) -> some View {
        modifier(WorkoutReplaceConflictConfirmation(
            currentVM: currentVM,
            pending: pending,
            onAfterReplace: onAfterReplace,
            onCancelReplace: onCancelReplace
        ))
    }
}
