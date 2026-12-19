//
//  CoachChatMessageOrderTests.swift
//  FitLogTests
//
//  Cache-friendly Coach message ordering, structured suffix parity, and legacy fallback.
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct CoachChatMessageOrderTests {
    let stubScope = AIServiceStubURLProtocolExclusiveScope()

    private let payload = CoachContextPayload(
        stablePrefix: "Split: Upper A → Lower A | 4x/wk | Mon, Wed, Fri, Sat",
        volatileTail: "As of 2026-12-19; today: Workout: Upper A; sessions last 7d: 3"
    )

    @Test func compactFlag_defaultsToEnabled() {
        let suite = UserDefaults(suiteName: "fitlog.tests.coach-compact.\(UUID().uuidString)")!
        #expect(CoachCompactSnapshotFlag.isEnabled(defaults: suite) == true)
        suite.set(false, forKey: CoachCompactSnapshotFlag.userDefaultsKey)
        #expect(CoachCompactSnapshotFlag.isEnabled(defaults: suite) == false)
        suite.set(true, forKey: CoachCompactSnapshotFlag.userDefaultsKey)
        #expect(CoachCompactSnapshotFlag.isEnabled(defaults: suite) == true)
    }

    @Test func orderedMessages_placesStablePrefixHistoryVolatileThenLatestUser() {
        let conversation: [(role: String, content: String)] = [
            ("user", "How was last week?"),
            ("assistant", "Solid volume."),
            ("user", "What should I do today?")
        ]
        let messages = AIService.orderedCoachChatMessages(conversation: conversation, payload: payload)

        #expect(messages.count == 6)
        #expect(messages[0].role == "system")
        #expect(messages[0].content == AIService.coachChatStaticSystemPrefix)
        #expect(messages[0].content.contains(AIService.coachChatStructuredSuffix))
        #expect(messages[1].role == "system")
        #expect(messages[1].content == "--- User's \(AppBrand.name) data snapshot ---\n" + payload.stablePrefix)
        #expect(messages[1].content.contains("Workout Log AI") == false)
        #expect(messages[2].role == "user")
        #expect(messages[2].content == "How was last week?")
        #expect(messages[3].role == "assistant")
        #expect(messages[3].content == "Solid volume.")
        #expect(messages[4].role == "system")
        #expect(messages[4].content == payload.volatileTail)
        #expect(messages[5].role == "user")
        #expect(messages[5].content == "What should I do today?")
        #expect(messages[0].content.contains(payload.volatileTail) == false)
        #expect(messages[1].content.contains("As of ") == false)
    }

    @Test func orderedMessages_atTwentyFourTurns_staysWithinTwentyEight() {
        var conversation: [(role: String, content: String)] = []
        for index in 1...11 {
            conversation.append(("user", "User turn \(index)"))
            conversation.append(("assistant", "Assistant turn \(index)"))
        }
        conversation.append(("user", "User turn 12"))
        conversation.append(("assistant", "Assistant turn 12"))
        conversation.append(("user", "Latest question"))
        #expect(conversation.count == 25)
        conversation = Array(conversation.suffix(24))
        #expect(conversation.count == 24)
        #expect(conversation.last?.role == "user")

        let messages = AIService.orderedCoachChatMessages(conversation: conversation, payload: payload)
        #expect(messages.count == 27)
        #expect(messages.count <= 28)
        #expect(messages[0].content == AIService.coachChatStaticSystemPrefix)
        #expect(messages[1].content.contains(payload.stablePrefix))
        #expect(messages[messages.count - 2].content == payload.volatileTail)
        #expect(messages.last?.content == conversation.last?.content)
    }

    @Test func payloadCoachChatAndStream_shareIdenticalPrefixAndStructuredSuffix() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .sse(deltas: ["Keep bracing."])
        }

        let service = makeService()
        let conversation: [(role: String, content: String)] = [
            ("user", "How should I squat?")
        ]
        let collected = try await collectStream(
            service.coachChatStream(conversation: conversation, payload: payload)
        )
        #expect(collected == "Keep bracing.")
        #expect(AIServiceStubURLProtocol.requestCount == 1)

        let streamMessages = try #require(requestMessages(from: AIServiceStubURLProtocol.requests.first))
        #expect(streamMessages[0]["content"] as? String == AIService.coachChatStaticSystemPrefix)
        #expect((streamMessages[0]["content"] as? String)?.contains(AIService.coachChatStructuredSuffix) == true)

        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Keep bracing.")
        }
        _ = try await service.coachChat(conversation: conversation, payload: payload)
        let nonStreamMessages = try #require(requestMessages(from: AIServiceStubURLProtocol.requests.first))

        #expect(streamMessages.count == nonStreamMessages.count)
        for index in streamMessages.indices {
            #expect(streamMessages[index]["role"] as? String == nonStreamMessages[index]["role"] as? String)
            #expect(streamMessages[index]["content"] as? String == nonStreamMessages[index]["content"] as? String)
        }
        #expect(nonStreamMessages[0]["content"] as? String == AIService.coachChatStaticSystemPrefix)
        #expect((nonStreamMessages[0]["content"] as? String)?.contains("swap_exercise") == true)
        #expect((nonStreamMessages[0]["content"] as? String)?.contains("openProgramBuilder, openPlanTab, openHomeTab") == true)
        #expect((nonStreamMessages[0]["content"] as? String)?.contains("\"applyToTemplate\": false") == true)
    }

    @Test func legacyFallback_keepsSingleSystemSnapshotLayout() async throws {
        let conversation: [(role: String, content: String)] = [
            ("user", "Hello")
        ]
        let snapshot = "Recent sessions: Push A"
        let legacy = AIService.legacyCoachChatMessages(
            conversation: conversation,
            contextSnapshot: snapshot,
            includeStructuredActions: true
        )
        #expect(legacy.count == 2)
        #expect(legacy[0].role == "system")
        #expect(legacy[0].content == AIService.coachChatSystemContent(
            contextSnapshot: snapshot,
            includeStructuredActions: true
        ))
        #expect(legacy[1].role == "user")

        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Hi")
        }
        _ = try await makeService().coachChat(
            conversation: conversation,
            contextSnapshot: snapshot,
            includeStructuredActions: true
        )
        let sent = try #require(requestMessages(from: AIServiceStubURLProtocol.requests.first))
        #expect(sent.count == 2)
        #expect(sent[0]["content"] as? String == legacy[0].content)
    }

    // MARK: - Helpers

    private func makeService() -> AIService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AIServiceStubURLProtocol.self]
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        return AIService(
            apiKey: "test-key",
            baseURL: nil,
            model: "gpt-test",
            session: URLSession(configuration: config)
        )
    }

    private func collectStream(_ stream: AsyncThrowingStream<String, Error>) async throws -> String {
        var collected = ""
        for try await chunk in stream {
            collected += chunk
        }
        return collected
    }

    private func requestMessages(from request: URLRequest?) -> [[String: Any]]? {
        guard let data = request.flatMap({ AIServiceStubURLProtocol.bodyData(from: $0) }) else { return nil }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return body?["messages"] as? [[String: Any]]
    }
}
