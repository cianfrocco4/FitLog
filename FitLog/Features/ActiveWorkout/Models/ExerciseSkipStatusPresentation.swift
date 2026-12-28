//
//  ExerciseSkipStatusPresentation.swift
//  FitLog
//
//  In-session skip / early-end captions from on-device skip records.
//

import Foundation

struct ExerciseSkipStatus: Equatable, Sendable {
    var endedEarly: Bool
    var reason: ExerciseSkipReason

    var caption: String {
        ExerciseSkipStatusPresentation.caption(endedEarly: endedEarly, reason: reason)
    }

    var accessibilityLabel: String {
        ExerciseSkipStatusPresentation.accessibilityLabel(endedEarly: endedEarly, reason: reason)
    }

    var systemImage: String {
        endedEarly ? "clock.fill" : "forward.end.fill"
    }
}

enum ExerciseSkipStatusPresentation {
    static func caption(endedEarly: Bool, reason: ExerciseSkipReason) -> String {
        let verb = endedEarly ? "Ended early" : "Skipped"
        return "\(verb) · \(reason.displayTitle)"
    }

    static func accessibilityLabel(endedEarly: Bool, reason: ExerciseSkipReason) -> String {
        let verb = endedEarly ? "Ended early" : "Skipped"
        return "\(verb), \(reason.displayTitle)"
    }

    /// Visible only while the exercise is still marked complete. Undo Done hides it.
    static func status(
        sessionID: UUID,
        exerciseID: UUID?,
        workoutExerciseRowID: UUID,
        isCompleted: Bool,
        records: [ExerciseSkipRecord]
    ) -> ExerciseSkipStatus? {
        guard isCompleted else { return nil }
        let match = records.last { record in
            record.sessionID == sessionID
                && (
                    record.workoutExerciseRowID == workoutExerciseRowID
                        || (exerciseID != nil && record.exerciseID == exerciseID)
                )
        }
        guard let match else { return nil }
        return ExerciseSkipStatus(endedEarly: match.endedEarly, reason: match.reason)
    }
}
