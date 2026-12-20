//
//  CoachActionCardRouter.swift
//  FitLog
//
//  Confirmation-gated parse / validate / apply / Undo routing for Coach action cards.
//  Mutations run only after an explicit Apply tap. Invalid actions are dropped silently.
//

import Foundation

struct CoachActionIngestResult: Equatable, Sendable {
    var reply: String
    var navigationActions: [CoachChatAction]
    var actionCards: [ValidatedCoachActionCard]
}

/// In-memory Apply / Undo coordinator. Holds the engine applier and the last mutable snapshot.
struct CoachActionCardRouter: Sendable {
    private(set) var applier: CoachActionApplier
    private(set) var mutableState: CoachActionMutableState

    init(
        applier: CoachActionApplier = CoachActionApplier(),
        mutableState: CoachActionMutableState = CoachActionMutableState()
    ) {
        self.applier = applier
        self.mutableState = mutableState
    }

    var latestAppliedActionId: UUID? { applier.appliedActionIds.last }

    mutating func replaceMutableState(_ state: CoachActionMutableState) {
        mutableState = state
    }

    mutating func reset() {
        applier = CoachActionApplier()
        mutableState = CoachActionMutableState()
    }

    /// Parses and validates an assistant reply. Never mutates workout, program, or template state.
    static func ingest(
        raw: String,
        context: CoachActionValidationContext
    ) -> CoachActionIngestResult {
        let parsed = CoachActionProposalParser.parse(raw)
        let validated = CoachActionValidator.validate(parsed.proposals, context: context)

        var navigation: [CoachChatAction] = []
        var cards: [ValidatedCoachActionCard] = []

        for card in validated.cards {
            let sanitized = Self.sanitizedNonDestructive(card)
            switch sanitized.payload {
            case .navigation(let kind):
                navigation.append(
                    CoachChatAction(
                        id: sanitized.id,
                        kind: kind,
                        title: sanitized.title,
                        detail: sanitized.detail.isEmpty ? nil : sanitized.detail,
                        prefill: sanitized.prefill
                    )
                )
            case .swapExercise, .editMesocycleDay, .applySessionAdjustment:
                cards.append(sanitized)
            }
        }

        let reply = parsed.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        return CoachActionIngestResult(
            reply: reply.isEmpty ? CoachActionProposalParser.stripJSONArtifacts(from: raw) : reply,
            navigationActions: navigation,
            actionCards: cards
        )
    }

    /// Recomputes Ready / Disabled for cards that have not been applied or undone.
    static func refreshedReadiness(
        _ cards: [ValidatedCoachActionCard],
        context: CoachActionValidationContext
    ) -> [ValidatedCoachActionCard] {
        cards.map { card in
            switch card.state {
            case .applied:
                return card
            case .undone:
                let proposal = CoachActionProposal(
                    id: card.id,
                    schemaVersion: card.schemaVersion,
                    title: card.title,
                    detail: card.detail,
                    payload: card.payload,
                    applyToTemplate: false,
                    prefill: card.prefill
                )
                switch CoachActionValidator.validate(proposal, context: context) {
                case .accepted(let next):
                    if case .ready = next.state {
                        return card
                    }
                    var disabled = Self.sanitizedNonDestructive(next)
                    disabled.state = next.state
                    return disabled
                case .rejected(let rejection):
                    var disabled = card
                    disabled.state = CoachActionCardState.disabled(reason: rejection.message)
                    return disabled
                }
            case .ready, .disabled:
                let proposal = CoachActionProposal(
                    id: card.id,
                    schemaVersion: card.schemaVersion,
                    title: card.title,
                    detail: card.detail,
                    payload: card.payload,
                    applyToTemplate: false,
                    prefill: card.prefill
                )
                switch CoachActionValidator.validate(proposal, context: context) {
                case .accepted(let next):
                    var refreshed = Self.sanitizedNonDestructive(next)
                    refreshed.state = next.state
                    return refreshed
                case .rejected(let rejection):
                    var disabled = card
                    disabled.state = CoachActionCardState.disabled(reason: rejection.message)
                    return disabled
                }
            }
        }
    }

    static func compactDiffText(for card: ValidatedCoachActionCard) -> String? {
        guard let diff = card.diff else { return nil }
        if !diff.compactPill.isEmpty { return diff.compactPill }
        if diff.beforeSummary.isEmpty && diff.afterSummary.isEmpty { return nil }
        return "\(diff.beforeSummary) → \(diff.afterSummary)"
    }

    /// Applies a ready mutation card. Disabled, applied, and navigation cards are ignored.
    @discardableResult
    mutating func apply(_ card: ValidatedCoachActionCard) -> ValidatedCoachActionCard {
        var next = Self.sanitizedNonDestructive(card)
        if case .undone = next.state {
            next.state = CoachActionCardState.ready
        }
        guard case .ready = next.state else { return next }
        if case .navigation = next.payload { return next }

        let before = mutableState
        mutableState = applier.apply(next, to: mutableState)
        guard mutableState != before else {
            // Swapping two days with identical visible content still needs a live
            // schedule write-back, even though the value-type records look unchanged.
            if case .editMesocycleDay(let payload) = next.payload, payload.operation == .swapDays {
                next.state = CoachActionCardState.applied
                return next
            }
            if applier.snapshot(for: next.id) != nil {
                mutableState = applier.undo(next.id, in: mutableState)
            }
            return next
        }
        next.state = CoachActionCardState.applied
        return next
    }

    /// Restores the LIFO snapshot for `actionId`. Only the latest applied card can undo.
    @discardableResult
    mutating func undo(_ actionId: UUID, card: ValidatedCoachActionCard) -> ValidatedCoachActionCard {
        var next = card
        guard applier.appliedActionIds.last == actionId else { return next }
        mutableState = applier.undo(actionId, in: mutableState)
        next.state = CoachActionCardState.undone
        return next
    }

    /// Session and program mutations stay off library templates unless the user later opts in.
    static func sanitizedNonDestructive(_ card: ValidatedCoachActionCard) -> ValidatedCoachActionCard {
        var next = card
        next.applyToTemplate = false
        switch next.payload {
        case .swapExercise(var payload):
            payload.applyToTemplate = false
            next.payload = .swapExercise(payload)
        case .editMesocycleDay(var payload):
            payload.applyToTemplate = false
            next.payload = .editMesocycleDay(payload)
        case .applySessionAdjustment(var payload):
            payload.applyToTemplate = false
            next.payload = .applySessionAdjustment(payload)
        case .navigation:
            break
        }
        return next
    }
}
