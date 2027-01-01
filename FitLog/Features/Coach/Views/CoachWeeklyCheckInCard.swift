//
//  CoachWeeklyCheckInCard.swift
//  FitLog
//
//  Once-a-week Coach check-in: last week's summary plus Before → After proposals.
//

import SwiftUI

struct CoachWeeklyCheckInCard: View {
    let checkIn: CoachWeeklyCheckIn
    var skippedProposalIDs: Set<UUID> = []
    var onApply: (CoachWeeklyCheckInProposal) -> Void
    var onSkipProposal: (CoachWeeklyCheckInProposal) -> Void
    var onAskWhy: (CoachWeeklyCheckInProposal) -> Void
    var onAskWeek: () -> Void
    var onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var bodySpacing: CGFloat {
        dynamicTypeSize >= .accessibility3 ? CarbideSpacing.sm : CarbideSpacing.md
    }

    private var summaryRowVerticalPadding: CGFloat {
        dynamicTypeSize >= .accessibility3 ? CarbideSpacing.xxs : CarbideSpacing.pillVerticalPadding
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: CarbideSpacing.hairlineDividerHeight)

            VStack(alignment: .leading, spacing: bodySpacing) {
                header
                summaryRows
                proposalList
                footerActions
                Text("General fitness guidance, not medical advice.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, CarbideSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: CarbideSpacing.hairlineDividerHeight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.coachWeeklyCheckIn)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: visibleProposals.map(\.id))
    }

    private var visibleProposals: [CoachWeeklyCheckInProposal] {
        checkIn.proposals.filter { !skippedProposalIDs.contains($0.id) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WEEKLY CHECK-IN")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(FitlogPalette.secondaryText)
            Text(checkIn.summary.headline)
                .carbideSectionHeader()
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text("Last week at a glance. Nothing changes until you tap Apply.")
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(checkIn.summary.accessibilitySummary)
    }

    private var summaryRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            summaryRow(checkIn.summary.adherenceLine)
            hairline
            summaryRow(checkIn.summary.prLine)
            hairline
            summaryRow(checkIn.summary.volumeLine)
            if let readiness = checkIn.summary.readinessLine {
                hairline
                summaryRow(readiness)
            }
            if let limitation = checkIn.summary.limitationLine {
                hairline
                summaryRow(limitation)
            }
            if let lock = checkIn.summary.consistencyLockLine {
                hairline
                summaryRow(lock)
            }
        }
    }

    private var proposalList: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            if visibleProposals.isEmpty {
                Text("No plan change this week. Dismiss when you're ready.")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            } else {
                ForEach(visibleProposals) { proposal in
                    CoachWeeklyCheckInProposalCard(
                        proposal: proposal,
                        onApply: { onApply(proposal) },
                        onSkip: { onSkipProposal(proposal) },
                        onAskWhy: { onAskWhy(proposal) }
                    )
                }
            }
        }
    }

    private var footerActions: some View {
        HStack(spacing: CarbideSpacing.sm) {
            Button("Ask Coach why", action: onAskWeek)
                .buttonStyle(.bordered)
                .frame(minHeight: CarbideHitTarget.minimum)
                .accessibilityLabel("Ask Coach why")
                .accessibilityHint("Opens a Premium Coach explanation of last week's check-in")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(FitLogA11yID.coachWeeklyCheckInAskWeek)

            Spacer(minLength: CarbideSpacing.xs)

            Button("Dismiss", action: onDismiss)
                .buttonStyle(.bordered)
                .frame(minHeight: CarbideHitTarget.minimum)
                .accessibilityLabel("Dismiss weekly check-in")
                .accessibilityHint("Hides this check-in until next week")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(FitLogA11yID.coachWeeklyCheckInDismiss)
        }
    }

    private func summaryRow(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(FitlogPalette.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, summaryRowVerticalPadding)
            .carbideTapTarget()
            .accessibilityLabel(text)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: CarbideSpacing.hairlineDividerHeight)
    }
}

struct CoachWeeklyCheckInProposalCard: View {
    let proposal: CoachWeeklyCheckInProposal
    var onApply: () -> Void
    var onSkip: () -> Void
    var onAskWhy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(proposal.card.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            if let diffText = CoachActionCardRouter.compactDiffText(for: proposal.card) {
                Text(diffText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityLabel("Change preview, \(diffText)")
            }

            if !proposal.card.detail.isEmpty {
                Text(proposal.card.detail)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            applyRow

            Button(action: onAskWhy) {
                Text("Ask Coach why")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ask Coach why")
            .accessibilityHint("Asks Coach to explain this adjustment")
            .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, CarbideSpacing.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.coachWeeklyCheckInProposal(proposal.id.uuidString))
    }

    @ViewBuilder
    private var applyRow: some View {
        switch proposal.card.state {
        case .ready:
            HStack(spacing: CarbideSpacing.sm) {
                Button("Apply", action: onApply)
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: CarbideHitTarget.minimum)
                    .accessibilityLabel("Apply")
                    .accessibilityHint("Confirm and apply this training change")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(FitLogA11yID.coachWeeklyCheckInApply(proposal.id.uuidString))

                Button("Skip", action: onSkip)
                    .buttonStyle(.bordered)
                    .frame(minHeight: CarbideHitTarget.minimum)
                    .accessibilityLabel("Skip")
                    .accessibilityHint("Skip this adjustment without changing your plan")
                    .accessibilityAddTraits(.isButton)
            }
        case .disabled(let reason):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: CarbideSpacing.sm) {
                    Button("Apply", action: {})
                        .buttonStyle(.borderedProminent)
                        .frame(minHeight: CarbideHitTarget.minimum)
                        .disabled(true)
                        .accessibilityLabel("Apply")
                        .accessibilityHint(reason)
                    Button("Skip", action: onSkip)
                        .buttonStyle(.bordered)
                        .frame(minHeight: CarbideHitTarget.minimum)
                        .accessibilityLabel("Skip")
                        .accessibilityHint("Skip this adjustment without changing your plan")
                }
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        case .applied:
            Label("Applied", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.success)
        case .undone:
            Text("Undone")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
        }
    }
}

#Preview("Weekly check-in") {
    CoachWeeklyCheckInCard(
        checkIn: previewCheckIn,
        onApply: { _ in },
        onSkipProposal: { _ in },
        onAskWhy: { _ in },
        onAskWeek: {},
        onDismiss: {}
    )
    .padding()
    .carbideScreen()
}

#Preview("Weekly check-in dark") {
    CoachWeeklyCheckInCard(
        checkIn: previewCheckIn,
        onApply: { _ in },
        onSkipProposal: { _ in },
        onAskWhy: { _ in },
        onAskWeek: {},
        onDismiss: {}
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

private var previewCheckIn: CoachWeeklyCheckIn {
    let exerciseId = UUID()
    let card = ValidatedCoachActionCard(
        id: UUID(),
        schemaVersion: 1,
        title: "Nudge Bench Press target",
        detail: "Last week Bench Press moved well. Add one rep to the working target.",
        payload: .applySessionAdjustment(
            ApplySessionAdjustmentPayload(
                exerciseId: exerciseId,
                targetReps: 9,
                targetSets: 3,
                reason: "Weekly check-in progression nudge"
            )
        ),
        diff: CoachActionDiff(
            beforeSummary: "Bench Press: 185 lb × 8-12 (3 sets)",
            afterSummary: "Bench Press: 185 lb × 9 (3 sets)",
            compactPill: "Bench Press: 185 lb × 8-12 (3 sets) → Bench Press: 185 lb × 9 (3 sets)"
        ),
        state: .ready,
        applyToTemplate: false
    )
    return CoachWeeklyCheckIn(
        summary: CoachWeeklyCheckInSummary(
            weekKey: "2026-W52",
            reviewedWeekKey: "2026-W51",
            headline: "Weekly check-in",
            adherenceLine: "Adherence: 3 of 4 planned sessions.",
            prLine: "PRs: 1 strength win, including Bench Press 185 lb.",
            volumeLine: "Volume: 12400 lb-reps, up from the week before.",
            readinessLine: "Readiness: averaged 68 last week, steady versus the week before.",
            limitationLine: "Limitations: Shoulder (avoid)",
            consistencyLockLine: nil,
            pauseAware: false
        ),
        proposals: [
            CoachWeeklyCheckInProposal(
                id: card.id,
                kind: .progressionNudge,
                card: card,
                whyPrompt: "Explain this weekly check-in adjustment.",
                targetDayKey: "2026-12-24"
            )
        ]
    )
}
