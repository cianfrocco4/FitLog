//
//  HistoryWeeklySessionsLineTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite
struct HistoryWeeklySessionsLineTests {
    @Test func zeroPlanned_usesSessionCountOnly() {
        #expect(HistoryWeeklySessionsLine.recapLine(completed: 0, planned: 0, lockActive: false) == "0 sessions")
        #expect(HistoryWeeklySessionsLine.recapLine(completed: 3, planned: 0, lockActive: false) == "3 sessions")
        #expect(!HistoryWeeklySessionsLine.recapLine(completed: 3, planned: 0, lockActive: false).contains(" of "))
    }

    @Test func unknownPlan_usesSessionCountOnly() {
        #expect(HistoryWeeklySessionsLine.recapLine(completed: 2, planned: nil, lockActive: false) == "2 sessions")
        #expect(HistoryWeeklySessionsLine.recapLine(completed: 1, planned: nil, lockActive: false) == "1 session")
    }

    @Test func positivePlanned_usesAdherencePhrase() {
        #expect(
            HistoryWeeklySessionsLine.recapLine(completed: 2, planned: 4, lockActive: false)
                == "2 of 4 planned sessions."
        )
        #expect(
            HistoryWeeklySessionsLine.recapLine(completed: 1, planned: 1, lockActive: false)
                == "1 of 1 planned session."
        )
    }

    @Test func singularAndPlural_sessionsOnly() {
        #expect(HistoryWeeklySessionsLine.sessionsOnly(completed: 0) == "0 sessions")
        #expect(HistoryWeeklySessionsLine.sessionsOnly(completed: 1) == "1 session")
        #expect(HistoryWeeklySessionsLine.sessionsOnly(completed: 2) == "2 sessions")
    }

    @Test func citesPlannedCount_onlyWhenPositive() {
        #expect(HistoryWeeklySessionsLine.citesPlannedCount(nil) == false)
        #expect(HistoryWeeklySessionsLine.citesPlannedCount(0) == false)
        #expect(HistoryWeeklySessionsLine.citesPlannedCount(3) == true)
    }
}