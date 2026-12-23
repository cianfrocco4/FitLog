//
//  HistorySessionsListAccessTests.swift
//  FitLogTests
//
//  Free users can browse every logged session. Overview analytics stay on the 30-day range.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct HistorySessionsListAccessTests {

    @Test func freeUser_sessionsList_includesWorkoutsOlderThan14Days() throws {
        let now = Date()
        let recent = completedSession(name: "Push A", ended: now.addingTimeInterval(-2 * 86400))
        let older = completedSession(name: "Pull A", ended: now.addingTimeInterval(-30 * 86400))
        let dataVM = try makeDataManager(sessions: [recent, older])
        let viewModel = HistoryViewModel()

        viewModel.recompute(dataVM: dataVM)
        viewModel.ensureSessionsData(dataVM: dataVM)

        let listedIDs = Set(viewModel.filteredSessionsForSessionsTab.map(\.id))
        #expect(listedIDs.contains(recent.id))
        #expect(listedIDs.contains(older.id))
        #expect(viewModel.sessionSections.flatMap(\.sessions).contains { $0.id == older.id })
        #expect(viewModel.sessionSummary(for: older).setCount == 0)
        #expect(viewModel.sessionSummary(for: older, dataVM: dataVM).setCount == 1)
        #expect(viewModel.sessionSummary(for: older).setCount == 1)
    }

    @Test func freeUser_sessionsSearch_findsWorkoutsOlderThan14Days() throws {
        let now = Date()
        let recent = completedSession(name: "Push A", ended: now.addingTimeInterval(-2 * 86400))
        let older = completedSession(name: "Pull A", ended: now.addingTimeInterval(-40 * 86400))
        let dataVM = try makeDataManager(sessions: [recent, older])
        let viewModel = HistoryViewModel()

        viewModel.recompute(dataVM: dataVM)
        viewModel.sessionsSearch = "Pull"

        let matches = viewModel.filteredSessionsForSessionsTab
        #expect(matches.count == 1)
        #expect(matches.first?.id == older.id)
    }

    @Test func overviewAnalytics_useThirtyDayRangeForFreeUsers() throws {
        let now = Date()
        let recent = completedSession(name: "Push A", ended: now.addingTimeInterval(-2 * 86400))
        let insideThirty = completedSession(name: "Legs A", ended: now.addingTimeInterval(-20 * 86400))
        let older = completedSession(name: "Pull A", ended: now.addingTimeInterval(-40 * 86400))
        let dataVM = try makeDataManager(sessions: [recent, insideThirty, older])
        let viewModel = HistoryViewModel()

        let clamped = HistoryOverviewPresentation.resolvedRange(selected: viewModel.dayRange, isPremium: false)
        #expect(clamped == .d30)
        viewModel.dayRange = clamped
        viewModel.recompute(dataVM: dataVM)

        let analyticsIDs = Set(viewModel.sessionsInDateRange.map(\.id))
        #expect(analyticsIDs.contains(recent.id))
        #expect(analyticsIDs.contains(insideThirty.id))
        #expect(!analyticsIDs.contains(older.id))
        #expect(viewModel.currentKPIs.sessions == 2)
        #expect(viewModel.filteredSessionsForSessionsTab.contains { $0.id == older.id })
        #expect(HistoryOverviewPresentation.heroChartState(sessionCount: viewModel.currentKPIs.sessions) == .chart)
    }

    @Test func freeUser_premiumAnalyticsAndExtendedRanges_remainGated() {
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .advancedAnalytics))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .unlimitedHistory))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .readinessTrends))
        #expect(HistoryDayRange.freeTierCases == [.d30])
        #expect(HistoryDayRange.allowsSelection(.d30, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.m3, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.y1, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.all, isPremium: false))
        #expect(HistoryDayRange.effectiveRange(selected: .m3, isPremium: false) == .d30)
        #expect(!ExerciseHistoryDataScope.allowsSelection(.allTime, isPremium: false))
        #expect(PremiumFeature.unlimitedHistory.paywallBullet.contains("heatmap"))
        #expect(!PremiumFeature.unlimitedHistory.paywallBullet.localizedCaseInsensitiveContains("14"))
    }

    private func makeDataManager(sessions: [WorkoutSession]) throws -> DataManager {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)
        dataVM.completedSessions = sessions
        return dataVM
    }

    private func completedSession(name: String, ended: Date) -> WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 1,
            recommendedReps: "8"
        )
        let loggedSet = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: ended,
            setType: .working
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: [exercise]),
            startTime: ended.addingTimeInterval(-3600),
            endTime: ended,
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: [loggedSet])
            ]
        )
    }
}
