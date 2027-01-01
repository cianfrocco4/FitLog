//
//  HistoryWeeklySessionsLine.swift
//  FitLog
//
//  Copy for History weekly recap session counts. Pure formatting for unit tests.
//

import Foundation

enum HistoryWeeklySessionsLine {
    /// Weekly recap subtitle on History (and related on-device recap surfaces).
    static func recapLine(
        completed: Int,
        planned: Int?,
        lockActive: Bool
    ) -> String {
        if lockActive {
            return consistencyLockLine(completed: completed)
        }
        if let planned, planned > 0 {
            return plannedAdherenceLine(completed: completed, planned: planned)
        }
        return sessionsOnly(completed: completed)
    }

    static func consistencyLockLine(completed: Int) -> String {
        if completed == 0 {
            return "Training stayed paused this week. Consistency Lock kept the streak intact."
        }
        if completed == 1 {
            return "1 session logged during a planned pause. The streak stayed protected."
        }
        return "\(completed) sessions logged during a planned pause. The streak stayed protected."
    }

    static func plannedAdherenceLine(completed: Int, planned: Int) -> String {
        let plannedNoun = planned == 1 ? "planned session" : "planned sessions"
        return "\(completed) of \(planned) \(plannedNoun)."
    }

    /// When plan count is unknown or zero — never emit “of 0 planned”.
    static func sessionsOnly(completed: Int) -> String {
        switch completed {
        case 1:
            return "1 session"
        default:
            return "\(completed) sessions"
        }
    }

    static func citesPlannedCount(_ planned: Int?) -> Bool {
        guard let planned else { return false }
        return planned > 0
    }
}