//
//  InSessionCoachViewModel.swift
//  FitLog
//
//  Session-scoped Coach chat for the Active Workout half-sheet.
//

import Foundation
import Observation

@Observable
@MainActor
final class InSessionCoachViewModel {
    private(set) var messages: [InSessionCoachMessage] = []
    private(set) var chips: [CoachPromptChip] = []
    var draft = ""
    var errorBanner: String?
    var isSending = false
    var premiumAccessRequired = false

    private var applyStore = InSessionCoachApplyStore()
    private var liveContext: InSessionCoachLiveContext?
    private var catalog: [Exercise] = []
    private var currentExercise: Exercise?
    private static let failedReplyText = "Coach could not answer just now. Try again."

    var canSend: Bool {
        !isSending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func refresh(
        context: InSessionCoachLiveContext?,
        catalog: [Exercise]
    ) {
        liveContext = context
        self.catalog = catalog
        if let context {
            chips = InSessionCoachPromptChipGenerator.chips(for: context)
            currentExercise = context.exerciseId.flatMap { id in catalog.first(where: { $0.id == id }) }
        } else {
            chips = []
            currentExercise = nil
        }
    }

    func sendChip(_ chip: CoachPromptChip) async {
        draft = chip.prompt
        await send()
    }

    func conversationTurns() -> [(role: String, content: String)] {
        var turns: [(role: String, content: String)] = []
        var index = 0
        while index < messages.count {
            let message = messages[index]
            if message.isUser {
                let next = index + 1 < messages.count ? messages[index + 1] : nil
                if let next, next.isFailureNotice {
                    index += 2
                    continue
                }
                turns.append((role: "user", content: message.text))
            } else if !message.isFailureNotice {
                turns.append((role: "assistant", content: message.text))
            }
            index += 1
        }
        return turns
    }

    func send(
        using replyProvider: (([(role: String, content: String)], String) async throws -> String)? = nil
    ) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending else { return }
        guard let liveContext else {
            errorBanner = "Start or resume a workout to ask Coach."
            return
        }

        isSending = true
        errorBanner = nil
        draft = ""
        messages.append(InSessionCoachMessage(isUser: true, text: text))

        let snapshot = InSessionCoachPromptBuilder.contextSnapshot(
            live: liveContext,
            catalogNames: catalog.map(\.name)
        )

        do {
            let raw: String
            if let replyProvider {
                raw = try await replyProvider(conversationTurns(), snapshot)
            } else {
                raw = "I can help with \(liveContext.exerciseName). Ask about a swap, the next set, or warm-ups."
            }
            ingestAssistantReply(raw, context: liveContext)
        } catch {
            errorBanner = Self.failedReplyText
            messages.append(
                InSessionCoachMessage(
                    isUser: false,
                    text: Self.failedReplyText,
                    isFailureNotice: true
                )
            )
        }
        isSending = false
    }

    func ingestAssistantReply(_ raw: String, context: InSessionCoachLiveContext) {
        let ingested = InSessionCoachActionValidator.ingest(
            raw: raw,
            catalog: catalog,
            context: context,
            currentExercise: currentExercise
        )
        let text = ingested.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        messages.append(
            InSessionCoachMessage(
                isUser: false,
                text: text.isEmpty ? "Here is a suggestion for this exercise." : text,
                action: ingested.action
            )
        )
    }

    /// Applies once. A second Apply for the same message/action is a no-op.
    @discardableResult
    func apply(
        messageId: UUID,
        mutate: (InSessionCoachValidatedAction) -> Bool
    ) -> Bool {
        guard let index = messages.firstIndex(where: { $0.id == messageId }),
              let action = messages[index].action
        else { return false }

        if applyStore.isApplied(actionId: action.id, messageId: messageId) || messages[index].isApplied {
            messages[index].isApplied = true
            return false
        }

        guard mutate(action) else { return false }
        _ = applyStore.markApplied(actionId: action.id, messageId: messageId)
        messages[index].isApplied = true
        return true
    }

    func isApplied(messageId: UUID) -> Bool {
        guard let message = messages.first(where: { $0.id == messageId }) else { return false }
        if message.isApplied { return true }
        if let action = message.action {
            return applyStore.isApplied(actionId: action.id, messageId: messageId)
        }
        return false
    }
}
