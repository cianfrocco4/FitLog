//
//  CoachChatViewModel.swift
//  FitLog
//
//  @Observable view model for the free-form Coach tab chat.
//

import Foundation
import Observation
import SwiftUI

private enum CoachChatLimits {
    static let maxMessageChars = 800
    static let maxAPIConversationMessages = 24
    static let sendCooldown: TimeInterval = 2
    static let streamPersistDebounce: TimeInterval = 0.5
}

/// Rollback flag for V2 snapshot compaction and cache-friendly Coach message ordering.
enum CoachCompactSnapshotFlag {
    static let userDefaultsKey = "fitlog.coach.compactSnapshotV2Enabled"

    /// Defaults to enabled. Set the UserDefaults key to `false` to restore the legacy snapshot layout.
    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: userDefaultsKey) == nil { return true }
        return defaults.bool(forKey: userDefaultsKey)
    }
}

@Observable @MainActor
final class CoachChatViewModel {
    private(set) var messages: [CoachChatMessage] = []
    private(set) var conversations: [CoachConversationSummary] = []
    private(set) var currentConversationID: UUID?
    private(set) var isSending = false
    private(set) var isStreaming = false
    private(set) var cooldownActive = false
    private(set) var starterPrompts: [String] = []
    private(set) var starterChips: [CoachPromptChip] = CoachPromptChipGenerator.chips(for: .empty)

    var draft = ""
    var errorBanner: String?
    /// Set when a send is blocked so the Coach screen can present `PaywallView`.
    var premiumAccessRequired = false
    var showRetry = false
    var contextSummary = CoachContextSummary(
        todayPlan: "",
        programSummary: "",
        workoutCount: 0,
        recentSessionCount: 0,
        sessionsThisWeek: 0,
        wasTruncated: false
    )

    var sendFeedbackCount = 0
    var receiveFeedbackCount = 0

    private var didBootstrap = false
    private var cachedContextSnapshot = ""
    private var cachedContextPayload: CoachContextPayload?
    private var lastSendTime: Date?
    private var sendTask: Task<Void, Never>?
    private var lastFailedUserText: String?
    private var lastStreamPersistTask: Task<Void, Never>?
    private var streamingAssistantPersisted = false
    private var actionRouter = CoachActionCardRouter()
    private var liveUndoSnapshots: [UUID: CoachActionLiveSnapshot] = [:]
    private var boundCurrentVM: CurrentWorkoutSessionViewModel?
    private var boundDisplayUnit: WeightDisplayUnit = .pounds
    private var cachedLimitationSummary = ""

    var canSend: Bool {
        !isSending && !cooldownActive && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isConversationEmpty: Bool { messages.isEmpty }

    // MARK: - Bootstrap

    func bindLiveActionContext(
        currentVM: CurrentWorkoutSessionViewModel,
        displayUnit: WeightDisplayUnit
    ) {
        boundCurrentVM = currentVM
        boundDisplayUnit = displayUnit
    }

    func bootstrap(dataVM: DataManager) {
        refreshContext(dataVM: dataVM)
        guard !didBootstrap else { return }
        didBootstrap = true

        dataVM.coachChatStore.pruneEmptyConversations()
        conversations = dataVM.coachChatStore.loadConversations()

        if let recent = conversations.first {
            loadConversation(id: recent.id, dataVM: dataVM)
        } else {
            currentConversationID = nil
            messages = []
        }
        attachCarbideScreenshotCoachActionsIfNeeded()
    }

    /// Action cards are not persisted on Coach messages. Reattach the screenshot
    /// suggestion in memory after the seeded thread loads. UI-test only.
    private func attachCarbideScreenshotCoachActionsIfNeeded() {
        guard FitLogUITestLaunch.shouldSeedCarbideScreenshotCoach else { return }
        guard let index = messages.lastIndex(where: { $0.role == .assistant }) else { return }
        guard messages[index].actions.isEmpty else { return }
        messages[index].actions = [
            CoachChatAction(
                kind: .openPlanTab,
                title: "Review Push A",
                detail: "Keep bench at 225 lb until the last sets stay crisp."
            )
        ]
    }

    func refreshContext(dataVM: DataManager) {
        contextSummary = CoachContextSummaryBuilder.build(dataVM: dataVM)
        cachedContextSnapshot = dataVM.coachDataContextSnapshot()
        if CoachCompactSnapshotFlag.isEnabled() {
            cachedContextPayload = dataVM.coachDataContextSnapshotV2()
        } else {
            cachedContextPayload = nil
        }
        starterChips = CoachPromptChipGenerator.chips(for: makePromptChipState(from: dataVM))
        starterPrompts = starterChips.map(\.prompt)
    }

    func setLimitationSummary(_ summary: String) {
        cachedLimitationSummary = summary
    }

    func applyAskCoachPrefill(_ prompt: String) {
        let cleaned = CoachPromptCopySanitizer.prompt(prompt)
        guard !cleaned.isEmpty else { return }
        draft = cleaned
    }

    private func makePromptChipState(from dataVM: DataManager) -> CoachPromptChipState {
        let calendar = Calendar.current
        let now = Date()
        let completed = dataVM.completedSessions.filter(\.isCompleted)
        let last = completed.max { lhs, rhs in
            (lhs.endTime ?? lhs.startTime) < (rhs.endTime ?? rhs.startTime)
        }
        let lastDate = last.flatMap { $0.endTime ?? $0.startTime }
        let daysAgo: Int? = lastDate.map {
            max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: calendar.startOfDay(for: now)).day ?? 0)
        }
        let dayKey = TrainingProgramState.dayKey(for: now, calendar: calendar)
        let readiness = dataVM.storedReadinessScore(dayKey: dayKey)
        let measuredReadiness: ReadinessScore? = {
            guard let readiness, readiness.isMeasured, readiness.score > 0 else { return nil }
            return readiness
        }()
        let resolved = TrainingScheduleEngine(calendar: calendar).resolve(
            date: now,
            program: dataVM.trainingProgram
        )
        let upcomingName: String?
        let isRestDay: Bool
        switch resolved {
        case .workout(let ref):
            upcomingName = dataVM.planLabel(for: ref)
            isRestDay = false
        case .rest:
            upcomingName = nil
            isRestDay = true
        case .unscheduled:
            upcomingName = nil
            isRestDay = false
        }

        return CoachPromptChipState(
            lastSessionName: last?.workout.name,
            lastSessionDaysAgo: daysAgo,
            readinessScore: measuredReadiness?.score,
            readinessBandTitle: measuredReadiness?.band.displayTitle,
            upcomingWorkoutName: upcomingName,
            isRestDay: isRestDay,
            limitationSummary: cachedLimitationSummary,
            sessionsThisWeek: dataVM.workoutsThisWeek,
            hasCompletedSessions: !completed.isEmpty
        )
    }

    // MARK: - Conversations

    func startNewConversation(dataVM: DataManager) {
        cancelSend(dataVM: dataVM)
        currentConversationID = nil
        messages = []
        draft = ""
        errorBanner = nil
        showRetry = false
        actionRouter.reset()
        liveUndoSnapshots = [:]
    }

    func loadConversation(id: UUID, dataVM: DataManager) {
        cancelSend(dataVM: dataVM)
        currentConversationID = id
        messages = dataVM.coachChatStore.loadMessages(conversationID: id)
        draft = ""
        errorBanner = nil
        showRetry = false
        actionRouter.reset()
        liveUndoSnapshots = [:]
    }

    func deleteConversation(id: UUID, dataVM: DataManager) {
        dataVM.coachChatStore.deleteConversation(id: id)
        refreshConversations(dataVM: dataVM)
        if currentConversationID == id {
            if let next = conversations.first {
                loadConversation(id: next.id, dataVM: dataVM)
            } else {
                startNewConversation(dataVM: dataVM)
            }
        }
    }

    func renameConversation(id: UUID, title: String, dataVM: DataManager) {
        dataVM.coachChatStore.renameConversation(id: id, title: title)
        refreshConversations(dataVM: dataVM)
    }

    func clearCurrentConversation(dataVM: DataManager) {
        guard let id = currentConversationID else {
            messages = []
            draft = ""
            return
        }
        dataVM.coachChatStore.clearConversationMessages(conversationID: id)
        messages = []
        draft = ""
        errorBanner = nil
        showRetry = false
        actionRouter.reset()
        liveUndoSnapshots = [:]
        refreshConversations(dataVM: dataVM)
    }

    // MARK: - Send

    func sendStarter(_ text: String, dataVM: DataManager, aiService: AIService, entitlementStore: EntitlementStore) {
        draft = text
        send(dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
    }

    func send(dataVM: DataManager, aiService: AIService, entitlementStore: EntitlementStore, regenerateFrom assistantID: UUID? = nil) {
        let trimmed: String
        let skipNewUserMessage: Bool

        if let assistantID,
           let assistantIndex = messages.firstIndex(where: { $0.id == assistantID }),
           let userIndex = messages[..<assistantIndex].lastIndex(where: { $0.role == .user }) {
            trimmed = messages[userIndex].text
            skipNewUserMessage = true
            let toRemove = Array(messages[assistantIndex...])
            undoAppliedCards(in: toRemove, dataVM: dataVM)
            messages.removeSubrange(assistantIndex...)
            if let conversationID = currentConversationID {
                for msg in toRemove {
                    dataVM.coachChatStore.deleteMessage(id: msg.id, conversationID: conversationID)
                }
            }
        } else {
            trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            skipNewUserMessage = false
        }

        guard !trimmed.isEmpty else { return }
        guard trimmed.count <= CoachChatLimits.maxMessageChars else {
            errorBanner = "Message is too long (max \(CoachChatLimits.maxMessageChars) characters)."
            return
        }
        if let last = lastSendTime, Date().timeIntervalSince(last) < CoachChatLimits.sendCooldown {
            beginCooldown()
            return
        }

        guard entitlementStore.hasAccess(to: .aiCoach) else {
            premiumAccessRequired = true
            AnalyticsService.shared.track(
                .aiBlockedByPaywall,
                properties: [
                    "feature": PremiumFeature.aiCoach.rawValue,
                    "source": PaywallSource.aiChat.rawValue
                ]
            )
            return
        }

        guard aiService.isConfigured else {
            errorBanner = AIServiceError.notConfigured.errorDescription
            return
        }

        ensureConversation(dataVM: dataVM)
        guard let conversationID = currentConversationID else { return }

        errorBanner = nil
        showRetry = false
        isSending = true
        isStreaming = false
        lastSendTime = Date()
        sendFeedbackCount += 1

        if !skipNewUserMessage {
            let userMsg = CoachChatMessage(role: .user, text: trimmed)
            appendMessage(userMsg, conversationID: conversationID, dataVM: dataVM, refreshList: false)
            draft = ""
        }

        let apiTurns = buildAPITurns()
        lastFailedUserText = trimmed
        let useCompactOrdering = CoachCompactSnapshotFlag.isEnabled()
        let snapshot = cachedContextSnapshot.isEmpty
            ? dataVM.coachDataContextSnapshot()
            : cachedContextSnapshot
        let payload: CoachContextPayload?
        if useCompactOrdering {
            if cachedContextPayload == nil {
                cachedContextPayload = dataVM.coachDataContextSnapshotV2()
            }
            payload = cachedContextPayload
        } else {
            payload = nil
        }

        streamingAssistantPersisted = false
        sendTask = Task {
            await performSend(
                apiTurns: apiTurns,
                snapshot: snapshot,
                payload: payload,
                conversationID: conversationID,
                dataVM: dataVM,
                aiService: aiService,
                addedUserMessageThisSend: !skipNewUserMessage
            )
        }
    }

    func retryLastSend(dataVM: DataManager, aiService: AIService, entitlementStore: EntitlementStore) {
        guard let trimmed = lastFailedUserText else { return }
        if let lastUser = messages.last(where: { $0.role == .user }), lastUser.text == trimmed {
            messages.removeAll { $0.id == lastUser.id }
            if let id = currentConversationID {
                dataVM.coachChatStore.deleteMessage(id: lastUser.id, conversationID: id)
            }
        }
        draft = trimmed
        showRetry = false
        errorBanner = nil
        send(dataVM: dataVM, aiService: aiService, entitlementStore: entitlementStore)
    }

    func cancelSend(dataVM: DataManager) {
        sendTask?.cancel()
        sendTask = nil
        lastStreamPersistTask?.cancel()
        lastStreamPersistTask = nil
        isSending = false
        isStreaming = false
        if let idx = messages.lastIndex(where: { $0.status == .streaming }) {
            var msg = messages[idx]
            if msg.text.isEmpty {
                messages.remove(at: idx)
                if let conversationID = currentConversationID {
                    dataVM.coachChatStore.deleteMessage(id: msg.id, conversationID: conversationID)
                }
            } else {
                applyIngestedReply(msg.text, to: &msg, dataVM: dataVM)
                msg.status = .sent
                messages[idx] = msg
                if let conversationID = currentConversationID {
                    persistAssistantMessage(msg, conversationID: conversationID, dataVM: dataVM, alreadyPersisted: streamingAssistantPersisted)
                }
            }
        }
        refreshConversations(dataVM: dataVM)
    }

    func setFeedback(_ feedback: CoachMessageFeedback?, messageID: UUID, dataVM: DataManager) {
        guard let conversationID = currentConversationID,
              let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].feedback = feedback
        _ = dataVM.coachChatStore.setFeedback(messageID: messageID, conversationID: conversationID, feedback: feedback)
    }

    func markActionApplied(actionID: UUID, messageID: UUID) {
        guard let msgIndex = messages.firstIndex(where: { $0.id == messageID }),
              let actionIndex = messages[msgIndex].actions.firstIndex(where: { $0.id == actionID }) else { return }
        let action = messages[msgIndex].actions[actionIndex]
        messages[msgIndex].actions[actionIndex] = CoachChatAction(
            id: action.id,
            kind: action.kind,
            title: action.title,
            detail: action.detail,
            prefill: action.prefill,
            isApplied: true
        )
    }

    func refreshActionCardReadiness(dataVM: DataManager) {
        let context = liveValidationContext(dataVM: dataVM)
        for index in messages.indices where !messages[index].actionCards.isEmpty {
            messages[index].actionCards = CoachActionCardRouter.refreshedReadiness(
                messages[index].actionCards,
                context: context
            )
        }
    }

    func canUndoActionCard(_ actionID: UUID) -> Bool {
        actionRouter.latestAppliedActionId == actionID
    }

    /// Explicit Apply. Receiving a Coach reply never calls this.
    @discardableResult
    func applyActionCard(actionID: UUID, messageID: UUID, dataVM: DataManager) -> Bool {
        refreshActionCardReadiness(dataVM: dataVM)
        guard let msgIndex = messages.firstIndex(where: { $0.id == messageID }),
              let cardIndex = messages[msgIndex].actionCards.firstIndex(where: { $0.id == actionID })
        else { return false }

        var card = messages[msgIndex].actionCards[cardIndex]
        switch card.state {
        case .ready, .undone:
            break
        case .disabled, .applied:
            return false
        }

        syncRouterFromLiveState(dataVM: dataVM)
        let liveBefore = CoachActionLiveStateAdapter.mutableState(
            dataVM: dataVM,
            currentVM: boundCurrentVM
        )
        let liveSnapshot = CoachActionLiveStateAdapter.captureLiveSnapshot(
            dataVM: dataVM,
            currentVM: boundCurrentVM
        )
        card = actionRouter.apply(card)
        guard case .applied = card.state else { return false }

        CoachActionLiveStateAdapter.writeBack(
            actionRouter.mutableState,
            dataVM: dataVM,
            currentVM: boundCurrentVM
        )
        if case .editMesocycleDay(let payload) = card.payload,
           payload.operation == .swapDays,
           let dayIndex = payload.dayIndex,
           let swapWith = payload.swapWithDayIndex,
           liveBefore.mesocycleDays == actionRouter.mutableState.mesocycleDays {
            CoachActionLiveStateAdapter.swapLiveScheduleDays(
                dayIndex: dayIndex,
                swapWithDayIndex: swapWith,
                dataVM: dataVM
            )
        }
        liveUndoSnapshots[card.id] = liveSnapshot
        messages[msgIndex].actionCards[cardIndex] = card
        refreshContext(dataVM: dataVM)
        return true
    }

    @discardableResult
    func undoActionCard(actionID: UUID, messageID: UUID, dataVM: DataManager) -> Bool {
        guard canUndoActionCard(actionID),
              let msgIndex = messages.firstIndex(where: { $0.id == messageID }),
              let cardIndex = messages[msgIndex].actionCards.firstIndex(where: { $0.id == actionID })
        else { return false }

        if let snapshot = liveUndoSnapshots[actionID] {
            guard CoachActionLiveStateAdapter.restoreLiveSnapshot(
                snapshot,
                dataVM: dataVM,
                currentVM: boundCurrentVM
            ) else { return false }
        } else {
            return false
        }

        let card = actionRouter.undo(actionID, card: messages[msgIndex].actionCards[cardIndex])
        guard case .undone = card.state else { return false }

        liveUndoSnapshots.removeValue(forKey: actionID)
        messages[msgIndex].actionCards[cardIndex] = card
        refreshActionCardReadiness(dataVM: dataVM)
        refreshContext(dataVM: dataVM)
        return true
    }

    private func undoAppliedCards(in messagesToRemove: [CoachChatMessage], dataVM: DataManager) {
        let removedIds = Set(messagesToRemove.flatMap { $0.actionCards.map(\.id) })
        while let latest = actionRouter.latestAppliedActionId, removedIds.contains(latest) {
            guard let message = messagesToRemove.first(where: { $0.actionCards.contains(where: { $0.id == latest }) }),
                  let card = message.actionCards.first(where: { $0.id == latest })
            else { break }
            if let snapshot = liveUndoSnapshots[latest] {
                guard CoachActionLiveStateAdapter.restoreLiveSnapshot(
                    snapshot,
                    dataVM: dataVM,
                    currentVM: boundCurrentVM
                ) else { break }
            }
            _ = actionRouter.undo(latest, card: card)
            liveUndoSnapshots.removeValue(forKey: latest)
        }
    }

    /// Test seam: ingest a structured assistant reply without sending or mutating live state.
    func ingestAssistantReplyForTesting(
        _ raw: String,
        messageID: UUID,
        dataVM: DataManager
    ) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        applyIngestedReply(raw, to: &messages[index], dataVM: dataVM)
    }

    func appendMessageForTesting(_ message: CoachChatMessage) {
        messages.append(message)
    }

    // MARK: - Private

    private func refreshConversations(dataVM: DataManager) {
        conversations = dataVM.coachChatStore.loadConversations()
    }

    private func ensureConversation(dataVM: DataManager) {
        guard currentConversationID == nil else { return }
        currentConversationID = dataVM.coachChatStore.createConversation()
    }

    private func appendMessage(
        _ message: CoachChatMessage,
        conversationID: UUID,
        dataVM: DataManager,
        refreshList: Bool
    ) {
        messages.append(message)
        trimMessagesIfNeeded(dataVM: dataVM, conversationID: conversationID)
        dataVM.coachChatStore.appendMessage(message, conversationID: conversationID)
        if refreshList {
            refreshConversations(dataVM: dataVM)
        }
    }

    private func trimMessagesIfNeeded(dataVM: DataManager, conversationID: UUID) {
        let maxCount = CoachChatStoreLimits.maxConversationMessages
        guard messages.count > maxCount else { return }
        let overflow = messages.prefix(messages.count - maxCount)
        for msg in overflow {
            dataVM.coachChatStore.deleteMessage(id: msg.id, conversationID: conversationID)
        }
        messages = Array(messages.suffix(maxCount))
    }

    private func buildAPITurns() -> [(role: String, content: String)] {
        let tail = Array(messages.suffix(CoachChatLimits.maxAPIConversationMessages))
        return tail.map { ($0.role == .user ? "user" : "assistant", $0.text) }
    }

    private func beginCooldown() {
        cooldownActive = true
        Task {
            try? await Task.sleep(for: .seconds(CoachChatLimits.sendCooldown))
            cooldownActive = false
        }
    }

    private func displayTextForStreaming(_ accumulated: String) -> String {
        AIService.stripPartialCoachJSONFenceForDisplay(accumulated)
    }

    private func upsertStreamingAssistant(_ assistant: inout CoachChatMessage) {
        if let index = messages.firstIndex(where: { $0.id == assistant.id }) {
            messages[index] = assistant
        } else {
            messages.append(assistant)
        }
    }

    private func persistAssistantMessage(
        _ assistant: CoachChatMessage,
        conversationID: UUID,
        dataVM: DataManager,
        alreadyPersisted: Bool
    ) {
        if alreadyPersisted {
            dataVM.coachChatStore.updateMessage(assistant, conversationID: conversationID)
        } else {
            dataVM.coachChatStore.appendMessage(assistant, conversationID: conversationID)
        }
    }

    private func scheduleDebouncedStreamPersist(
        assistant: CoachChatMessage,
        conversationID: UUID,
        dataVM: DataManager,
        alreadyPersisted: Bool
    ) {
        let willAppend = !alreadyPersisted
        lastStreamPersistTask?.cancel()
        let snapshot = assistant
        lastStreamPersistTask = Task {
            try? await Task.sleep(for: .seconds(CoachChatLimits.streamPersistDebounce))
            guard !Task.isCancelled else { return }
            var msg = snapshot
            msg.status = .streaming
            if willAppend {
                dataVM.coachChatStore.appendMessage(msg, conversationID: conversationID)
            } else {
                dataVM.coachChatStore.updateMessage(msg, conversationID: conversationID)
            }
        }
        streamingAssistantPersisted = true
    }

    private func performSend(
        apiTurns: [(role: String, content: String)],
        snapshot: String,
        payload: CoachContextPayload?,
        conversationID: UUID,
        dataVM: DataManager,
        aiService: AIService,
        addedUserMessageThisSend: Bool
    ) async {
        var assistant = CoachChatMessage(role: .assistant, text: "", status: .streaming)
        var assistantCreated = false
        var accumulated = ""
        let onDeviceSnapshot: String = {
            if let payload {
                let parts = [payload.stablePrefix, payload.volatileTail]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                return parts.joined(separator: "\n")
            }
            return snapshot
        }()

        // Short single-turn prompts prefer on-device Apple Intelligence when available.
        if apiTurns.count == 1,
           let only = apiTurns.first,
           only.role == "user",
           only.content.count <= 400,
           AIRoutingService.shared.onDeviceAvailability.isAvailable {
            do {
                let system = "You are \(AppBrand.name) Coach. Be concise. Not medical advice. Use the snapshot as ground truth.\n\n\(onDeviceSnapshot)"
                let routed = try await AIRoutingService.shared.shortCoachReply(
                    system: system,
                    user: only.content,
                    isPremium: true,
                    preferOnDevice: true,
                    aiService: aiService,
                    cloudFallback: {
                        if let payload {
                            return try await aiService.coachChat(conversation: apiTurns, payload: payload)
                        }
                        return try await aiService.coachChat(conversation: apiTurns, contextSnapshot: snapshot)
                    }
                )
                applyIngestedReply(routed.text, to: &assistant, dataVM: dataVM)
                assistant.status = .sent
                messages.append(assistant)
                persistAssistantMessage(assistant, conversationID: conversationID, dataVM: dataVM, alreadyPersisted: false)
                refreshConversations(dataVM: dataVM)
                isSending = false
                isStreaming = false
                receiveFeedbackCount += 1
                beginCooldown()
                return
            } catch {
                // Fall through to streaming cloud path.
            }
        }

        do {
            let stream: AsyncThrowingStream<String, Error>
            if let payload {
                stream = aiService.coachChatStream(conversation: apiTurns, payload: payload)
            } else {
                stream = aiService.coachChatStream(conversation: apiTurns, contextSnapshot: snapshot)
            }
            for try await chunk in stream {
                try Task.checkCancellation()
                accumulated += chunk

                if !assistantCreated {
                    isStreaming = true
                    assistantCreated = true
                }
                assistant.text = displayTextForStreaming(accumulated)
                upsertStreamingAssistant(&assistant)
                scheduleDebouncedStreamPersist(
                    assistant: assistant,
                    conversationID: conversationID,
                    dataVM: dataVM,
                    alreadyPersisted: streamingAssistantPersisted
                )
            }

            if accumulated.isEmpty {
                let raw: String
                if let payload {
                    raw = try await aiService.coachChat(conversation: apiTurns, payload: payload)
                } else {
                    raw = try await aiService.coachChat(
                        conversation: apiTurns,
                        contextSnapshot: snapshot,
                        includeStructuredActions: true
                    )
                }
                accumulated = raw
                applyIngestedReply(raw, to: &assistant, dataVM: dataVM)
                if !assistantCreated {
                    isStreaming = true
                    assistantCreated = true
                    upsertStreamingAssistant(&assistant)
                }
            } else {
                applyIngestedReply(accumulated, to: &assistant, dataVM: dataVM)
            }

            lastStreamPersistTask?.cancel()
            lastStreamPersistTask = nil
            assistant.status = .sent
            upsertStreamingAssistant(&assistant)
            persistAssistantMessage(assistant, conversationID: conversationID, dataVM: dataVM, alreadyPersisted: streamingAssistantPersisted)
            trimMessagesIfNeeded(dataVM: dataVM, conversationID: conversationID)
            receiveFeedbackCount += 1
            errorBanner = nil
            showRetry = false
        } catch is CancellationError {
            lastStreamPersistTask?.cancel()
            lastStreamPersistTask = nil
            if assistantCreated {
                if assistant.text.isEmpty {
                    messages.removeAll { $0.id == assistant.id }
                    if streamingAssistantPersisted {
                        dataVM.coachChatStore.deleteMessage(id: assistant.id, conversationID: conversationID)
                    }
                } else {
                    applyIngestedReply(accumulated, to: &assistant, dataVM: dataVM)
                    assistant.status = .sent
                    upsertStreamingAssistant(&assistant)
                    persistAssistantMessage(assistant, conversationID: conversationID, dataVM: dataVM, alreadyPersisted: streamingAssistantPersisted)
                }
            }
        } catch {
            lastStreamPersistTask?.cancel()
            lastStreamPersistTask = nil
            if assistantCreated {
                messages.removeAll { $0.id == assistant.id }
                if streamingAssistantPersisted {
                    dataVM.coachChatStore.deleteMessage(id: assistant.id, conversationID: conversationID)
                }
            }
            if addedUserMessageThisSend, let lastUser = messages.last(where: { $0.role == .user }) {
                messages.removeAll { $0.id == lastUser.id }
                dataVM.coachChatStore.deleteMessage(id: lastUser.id, conversationID: conversationID)
                draft = lastUser.text
            }
            errorBanner = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            showRetry = true
        }

        isSending = false
        isStreaming = false
        sendTask = nil
        refreshConversations(dataVM: dataVM)
    }

    private func liveValidationContext(dataVM: DataManager) -> CoachActionValidationContext {
        CoachActionLiveStateAdapter.validationContext(
            dataVM: dataVM,
            currentVM: boundCurrentVM,
            displayUnit: boundDisplayUnit
        )
    }

    private func syncRouterFromLiveState(dataVM: DataManager) {
        actionRouter.replaceMutableState(
            CoachActionLiveStateAdapter.mutableState(
                dataVM: dataVM,
                currentVM: boundCurrentVM
            )
        )
    }

    private func applyIngestedReply(_ raw: String, to message: inout CoachChatMessage, dataVM: DataManager) {
        let ingested = CoachActionCardRouter.ingest(
            raw: raw,
            context: liveValidationContext(dataVM: dataVM)
        )
        message.text = ingested.reply
        message.actions = ingested.navigationActions
        message.actionCards = ingested.actionCards
    }
}
