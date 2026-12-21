//
//  WeeklyInsightCard.swift
//  FitLog
//

import SwiftUI

struct WeeklyInsightCard: View {
    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var aiService: AIService
    @Environment(EntitlementStore.self) private var entitlementStore

    @State private var viewModel = InsightsViewModel()
    @State private var isExpanded = false
    var readinessTrendSummaries: [String] = []
    var sessionsThisWeek: Int = 0
    var recapSubtitle: String = ""
    var recapDetail: String? = nil
    var metWeeklyGoal: Bool = false

    var body: some View {
        if HomeWeekInReviewPolicy.shouldShow(sessionsThisWeek: sessionsThisWeek) {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Week in review")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(FitlogPalette.primaryText)
                            if !recapSubtitle.isEmpty {
                                Text(recapSubtitle)
                                    .font(.caption)
                                    .foregroundStyle(FitlogPalette.secondaryText)
                            }
                        }
                        Spacer(minLength: 8)
                        if metWeeklyGoal {
                            Text("Goal met")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.success)
                        }
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(collapsedAccessibilityLabel)
                .accessibilityHint(isExpanded ? "Collapses this week's recap" : "Shows this week's recap")
                .accessibilityIdentifier("home.weekInReview")
                .accessibilityAddTraits(.isButton)

                if isExpanded {
                    expandedContent
                        .padding(.bottom, 12)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(FitlogPalette.hairline)
                    .frame(height: 1)
            }
            .task(id: insightLoadKey) {
                guard isExpanded else { return }
                await loadInsightIfNeeded()
            }
            .sheet(isPresented: $viewModel.showPaywall) {
                PaywallView(triggerFeature: .aiCoach, analyticsSource: PaywallSource.weeklyInsight.rawValue)
                    .environment(entitlementStore)
            }
            .accessibilityElement(children: .contain)
        }
    }

    private var collapsedAccessibilityLabel: String {
        var parts = ["Week in review"]
        if !recapSubtitle.isEmpty { parts.append(recapSubtitle) }
        if metWeeklyGoal { parts.append("Goal met") }
        return parts.joined(separator: ". ")
    }

    @ViewBuilder
    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let recapDetail, !recapDetail.isEmpty {
                Text(recapDetail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if viewModel.isLoading {
                ProgressView()
                    .accessibilityLabel("Loading week in review")
            } else if let insight = viewModel.insight {
                Text(insight.title)
                    .font(.subheadline.weight(.semibold))
                Text(HomeWeekInReviewPolicy.cappedNarrative(insight.narrative))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                let highlights = HomeWeekInReviewPolicy.cappedItems(insight.highlights)
                if !highlights.isEmpty {
                    bulletBlock(title: "Highlights", items: highlights, systemImage: "checkmark.circle")
                }
                let risks = HomeWeekInReviewPolicy.cappedItems(insight.risks)
                if !risks.isEmpty {
                    bulletBlock(title: "Watch", items: risks, systemImage: "exclamationmark.triangle")
                }
                let nextActions = HomeWeekInReviewPolicy.cappedItems(insight.nextActions)
                if !nextActions.isEmpty {
                    bulletBlock(title: "Next", items: nextActions, systemImage: "arrow.right.circle")
                }

                Text("Not medical advice · \(insight.routeUsed.rawValue)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                if entitlementStore.isPremium {
                    Button("Refresh") {
                        Task {
                            await viewModel.regenerate(
                                dataVM: dataVM,
                                aiService: aiService,
                                entitlementStore: entitlementStore,
                                readinessTrendSummaries: readinessTrendSummaries,
                                sessionsThisWeek: sessionsThisWeek
                            )
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .accessibilityHint("Regenerates this week's insight")
                }
            } else if !entitlementStore.hasResolvedEntitlements {
                Text("Checking Premium status…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if !entitlementStore.isPremium {
                Text("Premium unlocks a short summary of your training week.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("See Premium") { viewModel.showPaywall = true }
                    .buttonStyle(.bordered)
            } else {
                Text("A short private summary of this week's training.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Generate insight") {
                    Task { await loadInsightIfNeeded() }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var insightLoadKey: String {
        "\(isExpanded)-\(sessionsThisWeek)-\(entitlementStore.hasResolvedEntitlements)-\(entitlementStore.isPremium)"
    }

    private func loadInsightIfNeeded() async {
        guard HomeWeekInReviewPolicy.shouldGenerateInsight(sessionsThisWeek: sessionsThisWeek) else { return }
        if viewModel.insight == nil,
           let cached = WeeklyInsightCache.load(weekKey: WeeklyInsightCache.weekKey()) {
            viewModel.insight = cached
            return
        }
        guard entitlementStore.hasResolvedEntitlements, entitlementStore.isPremium else { return }
        guard !viewModel.isLoading else { return }
        await viewModel.loadCachedOrGenerate(
            dataVM: dataVM,
            aiService: aiService,
            entitlementStore: entitlementStore,
            readinessTrendSummaries: readinessTrendSummaries,
            sessionsThisWeek: sessionsThisWeek
        )
    }

    private func bulletBlock(title: String, items: [String], systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: systemImage)
                    .font(.caption)
            }
        }
    }
}
