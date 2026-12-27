//
//  CompletionShareReviewGate.swift
//  FitLog
//
//  Keeps the completion-triggered App Store review off the share preview and the
//  system share sheet. The prompt still fires on completion when the user never shares.
//

import Foundation

struct CompletionShareReviewGate: Equatable {
    /// Wait long enough for a tap on Image to win, short enough that the prompt
    /// still appears on the completion sheet when the user is just reading it.
    static let settleBeforeReviewNanoseconds: UInt64 = 1_000_000_000

    private(set) var shareVisible = false
    private(set) var didRequest = false

    enum Action: Equatable {
        case request
        case none
    }

    /// Completion sheet has been up and the user has not opened share.
    mutating func completionSettled() -> Action {
        guard !didRequest, !shareVisible else { return .none }
        didRequest = true
        return .request
    }

    mutating func shareBecameVisible() {
        shareVisible = true
    }

    /// Preview and activity sheet are both gone.
    mutating func shareDismissed() -> Action {
        shareVisible = false
        guard !didRequest else { return .none }
        didRequest = true
        return .request
    }

    /// Completion sheet went away without a share sheet on top.
    mutating func completionDismissed() -> Action {
        guard !didRequest, !shareVisible else { return .none }
        didRequest = true
        return .request
    }

    /// A queued review was already handed to the coordinator.
    mutating func markRequested() {
        didRequest = true
        shareVisible = false
    }

    /// The coordinator did not request a review (paywall collision or ineligible).
    /// Leave the gate open so a later dismiss can evaluate again without burning the prompt.
    mutating func releaseUnfulfilledRequest() {
        didRequest = false
    }
}
