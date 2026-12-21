//
//  InsightsViewModelWeekGatingTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@MainActor
private final class CountingWeeklyInsightModel: OnDeviceLanguageModel {
    var availability: OnDeviceAIAvailability = .available
    private(set) var weeklyInsightCalls = 0

    func generateDailyAdjustment(context: DailyAdjustContextPack) async throws -> DailyAdjustmentProposal {
        DailyAdjustmentProposal(
            summary: "On-device",
            changes: [DailyAdjustmentChange(kind: .keepAsPlanned, detail: "OK")],
            rationale: "Test",
            disclaimerAck: true,
            routeUsed: .onDevice
        )
    }

    func generateWeeklyInsight(weekKey: String, contextText: String) async throws -> WeeklyInsight {
        weeklyInsightCalls += 1
        try await Task.sleep(nanoseconds: 40_000_000)
        return WeeklyInsight(
            weekKey: weekKey,
            title: "Week in review",
            narrative: "Counted generation",
            highlights: ["H"],
            risks: [],
            nextActions: ["A"],
            routeUsed: .onDevice,
            generatedAt: .now
        )
    }

    func rankSubstitutions(prompt: String) async throws -> [ExerciseSubstitutionCandidate] { [] }
    func generateFormCues(prompt: String) async throws -> [String] { [] }
    func shortCoachReply(system: String, user: String) async throws -> String { "ok" }
}

@Suite struct InsightsViewModelWeekGatingTests {
    @Test @MainActor func zeroSessions_makesZeroAICalls() async throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let entitlements = EntitlementStore()
        entitlements.setPremiumForTesting(true)

        let model = CountingWeeklyInsightModel()
        let viewModel = InsightsViewModel(router: AIRoutingService(onDeviceModel: model))
        let aiService = AIService(apiKey: nil, baseURL: nil)

        await viewModel.loadCachedOrGenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 0
        )
        await viewModel.regenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 0
        )

        #expect(model.weeklyInsightCalls == 0)
        #expect(viewModel.insight == nil)
        #expect(!viewModel.isLoading)
    }

    @Test @MainActor func loggedSessions_allowInsightGeneration() async throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let entitlements = EntitlementStore()
        entitlements.setPremiumForTesting(true)

        let weekKey = WeeklyInsightCache.weekKey()
        UserDefaults.standard.removeObject(forKey: "fitlog.weeklyInsight.\(weekKey)")

        let model = CountingWeeklyInsightModel()
        let viewModel = InsightsViewModel(router: AIRoutingService(onDeviceModel: model))

        await viewModel.regenerate(
            dataVM: dataVM,
            aiService: AIService(apiKey: nil, baseURL: nil),
            entitlementStore: entitlements,
            sessionsThisWeek: 2
        )

        #expect(model.weeklyInsightCalls == 1)
        #expect(viewModel.insight?.narrative == "Counted generation")
    }

    @Test @MainActor func overlappingGenerate_isSingleFlight() async throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let entitlements = EntitlementStore()
        entitlements.setPremiumForTesting(true)

        let weekKey = WeeklyInsightCache.weekKey()
        UserDefaults.standard.removeObject(forKey: "fitlog.weeklyInsight.\(weekKey)")

        let model = CountingWeeklyInsightModel()
        let viewModel = InsightsViewModel(router: AIRoutingService(onDeviceModel: model))
        let aiService = AIService(apiKey: nil, baseURL: nil)

        async let first: Void = viewModel.regenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 2
        )
        async let second: Void = viewModel.regenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 2
        )
        _ = await (first, second)

        #expect(model.weeklyInsightCalls == 1)
        #expect(viewModel.insight?.narrative == "Counted generation")
    }

    @Test @MainActor func overlappingGenerate_rerunsWhenSessionCountChanges() async throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let entitlements = EntitlementStore()
        entitlements.setPremiumForTesting(true)

        let weekKey = WeeklyInsightCache.weekKey()
        UserDefaults.standard.removeObject(forKey: "fitlog.weeklyInsight.\(weekKey)")

        let model = CountingWeeklyInsightModel()
        let viewModel = InsightsViewModel(router: AIRoutingService(onDeviceModel: model))
        let aiService = AIService(apiKey: nil, baseURL: nil)

        async let first: Void = viewModel.regenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 1
        )
        try await Task.sleep(nanoseconds: 10_000_000)
        await viewModel.regenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlements,
            sessionsThisWeek: 2
        )
        await first

        #expect(model.weeklyInsightCalls == 2)
        #expect(viewModel.insight?.narrative == "Counted generation")
    }

    @Test @MainActor func cachedInsight_requiresPremium() async throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let entitlements = EntitlementStore()
        entitlements.setPremiumForTesting(false)

        let weekKey = WeeklyInsightCache.weekKey()
        WeeklyInsightCache.save(
            WeeklyInsight(
                weekKey: weekKey,
                title: "Week in review",
                narrative: "Cached premium summary",
                highlights: [],
                risks: [],
                nextActions: [],
                routeUsed: .heuristic,
                generatedAt: .now
            )
        )

        let model = CountingWeeklyInsightModel()
        let viewModel = InsightsViewModel(router: AIRoutingService(onDeviceModel: model))
        await viewModel.loadCachedOrGenerate(
            dataVM: dataVM,
            aiService: AIService(apiKey: nil, baseURL: nil),
            entitlementStore: entitlements,
            sessionsThisWeek: 2
        )

        #expect(viewModel.insight == nil)
        #expect(model.weeklyInsightCalls == 0)
        UserDefaults.standard.removeObject(forKey: "fitlog.weeklyInsight.\(weekKey)")
    }
}
