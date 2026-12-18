//
//  DailyAdjustHeuristicsTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct DailyAdjustHeuristicsTests {
    @Test func highReadinessKeepsPlan() {
        let proposal = DailyAdjustHeuristics.proposal(for: DailyAdjustContextPack(
            dayKey: "2026-07-26",
            readinessScore: 80,
            readinessSummary: "Good",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true
        ))
        #expect(proposal.changes.contains(where: { $0.kind == .keepAsPlanned }))
    }

    @Test func placeholderScoreIsNotTreatedAsZeroOrFiftyFive() {
        let proposal = DailyAdjustHeuristics.proposal(for: DailyAdjustContextPack(
            dayKey: "2026-12-18",
            readinessScore: 0,
            readinessSummary: "Connect Apple Health",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true,
            readinessComponentCount: 0
        ))
        #expect(proposal.changes.contains(where: { $0.kind == .keepAsPlanned }))
        #expect(!proposal.rationale.contains("55"))
        #expect(!proposal.rationale.contains("0/100"))
    }

    @Test func nilScoreIsNotFabricated() {
        let proposal = DailyAdjustHeuristics.proposal(for: DailyAdjustContextPack(
            dayKey: "2026-12-18",
            readinessScore: nil,
            readinessSummary: "No readiness score yet",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: false
        ))
        #expect(proposal.changes.contains(where: { $0.kind == .keepAsPlanned }))
        #expect(!proposal.rationale.contains("55"))
        #expect(proposal.rationale.contains("no readiness score"))
    }

    @Test func skipPolicyDoesNotTellUserTodayBecomesAFlexDay() {
        let proposal = DailyAdjustHeuristics.proposal(for: DailyAdjustContextPack(
            dayKey: "2026-12-18",
            readinessScore: 30,
            readinessSummary: "Low",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "high",
            userNote: "",
            hasDynamicProgram: true,
            readinessComponentCount: 4,
            busyDayPolicy: .skip
        ))
        let lighter = proposal.changes.first { $0.kind == .makeLighter }
        #expect(lighter != nil)
        #expect(lighter?.detail.localizedCaseInsensitiveContains("flex") == false)
        #expect(lighter?.detail.localizedCaseInsensitiveContains("stays on the plan") == true)
    }
}
