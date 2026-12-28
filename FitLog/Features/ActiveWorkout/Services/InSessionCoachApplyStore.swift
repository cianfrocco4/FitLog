//
//  InSessionCoachApplyStore.swift
//  FitLog
//
//  Idempotent Apply tracking keyed by message / action identity.
//

import Foundation

struct InSessionCoachApplyStore: Equatable, Sendable {
    private(set) var appliedActionIds: Set<UUID> = []
    private(set) var appliedMessageIds: Set<UUID> = []

    func isApplied(actionId: UUID, messageId: UUID) -> Bool {
        appliedActionIds.contains(actionId) || appliedMessageIds.contains(messageId)
    }

    /// Returns `true` the first time this action/message pair is applied.
    mutating func markApplied(actionId: UUID, messageId: UUID) -> Bool {
        if isApplied(actionId: actionId, messageId: messageId) {
            return false
        }
        appliedActionIds.insert(actionId)
        appliedMessageIds.insert(messageId)
        return true
    }
}
