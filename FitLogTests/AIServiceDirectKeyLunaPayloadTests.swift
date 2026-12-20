//
//  AIServiceDirectKeyLunaPayloadTests.swift
//  FitLogTests
//
//  Direct OpenAI calls (no proxy) must send gpt-6-luna the completion-token
//  fields that model requires. Proxy calls keep max_tokens for the server remap.
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct AIServiceDirectKeyLunaPayloadTests {
    let stubScope = AIServiceStubURLProtocolExclusiveScope()

    @Test func directKeyLunaBody_usesCompletionTokensAndReasoningNone() {
        let body = AIService.chatCompletionsRequestBody(
            model: "gpt-6-luna",
            messages: [["role": "user", "content": "hi"] as [String: Any]],
            maxTokens: 1400,
            temperature: 0.28,
            jsonObject: true,
            useProxy: false
        )

        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(intValue(body["max_completion_tokens"]) == 1400)
        #expect(body["reasoning_effort"] as? String == "none")
        #expect(body["max_tokens"] == nil)
        #expect(doubleValue(body["temperature"]) == 0.28)
        #expect((body["response_format"] as? [String: String])?["type"] == "json_object")
    }

    @Test func directKeyLunaSnapshotBody_keepsLunaCompletionParams() {
        let body = AIService.chatCompletionsRequestBody(
            model: "gpt-6-luna-2026-09-22",
            messages: [["role": "user", "content": "hi"] as [String: Any]],
            maxTokens: 16,
            stream: true,
            useProxy: false
        )

        #expect(intValue(body["max_completion_tokens"]) == 16)
        #expect(body["reasoning_effort"] as? String == "none")
        #expect(body["max_tokens"] == nil)
        #expect(body["stream"] as? Bool == true)
    }

    @Test func directKeyLegacyModelBody_keepsMaxTokens() {
        let body = AIService.chatCompletionsRequestBody(
            model: "gpt-5-mini",
            messages: [["role": "user", "content": "hi"] as [String: Any]],
            maxTokens: 500,
            temperature: 0.28,
            useProxy: false
        )

        #expect(intValue(body["max_tokens"]) == 500)
        #expect(body["max_completion_tokens"] == nil)
        #expect(body["reasoning_effort"] == nil)
        #expect(doubleValue(body["temperature"]) == 0.28)
    }

    @Test func proxyLunaBody_keepsMaxTokensForServerRemap() {
        let body = AIService.chatCompletionsRequestBody(
            model: "gpt-6-luna",
            messages: [["role": "user", "content": "hi"] as [String: Any]],
            maxTokens: 1400,
            temperature: 0.28,
            useProxy: true
        )

        #expect(intValue(body["max_tokens"]) == 1400)
        #expect(body["max_completion_tokens"] == nil)
        #expect(body["reasoning_effort"] == nil)
        #expect(doubleValue(body["temperature"]) == 0.28)
    }

    @Test func directKeyLunaCoachChat_sendsLunaParamsToOpenAI() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Hello")
        }

        let reply = try await makeDirectService(model: "gpt-6-luna").coachChat(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        )
        #expect(reply == "Hello")
        #expect(AIServiceStubURLProtocol.requestCount == 1)

        let request = try #require(AIServiceStubURLProtocol.requests.first)
        #expect(request.url?.host == "api.openai.com")
        let body = try #require(jsonBody(from: request))
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(intValue(body["max_completion_tokens"]) == 1400)
        #expect(body["reasoning_effort"] as? String == "none")
        #expect(body["max_tokens"] == nil)
    }

    @Test func directKeyLunaCoachChatStream_sendsLunaParamsToOpenAI() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .sse(deltas: ["Hello"])
        }

        var collected = ""
        for try await chunk in makeDirectService(model: "gpt-6-luna").coachChatStream(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        ) {
            collected += chunk
        }

        #expect(collected == "Hello")
        #expect(AIServiceStubURLProtocol.requestCount == 1)
        let body = try #require(jsonBody(from: AIServiceStubURLProtocol.requests.first))
        #expect(intValue(body["max_completion_tokens"]) == 1400)
        #expect(body["reasoning_effort"] as? String == "none")
        #expect(body["max_tokens"] == nil)
        #expect(body["stream"] as? Bool == true)
    }

    private func makeDirectService(model: String) -> AIService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AIServiceStubURLProtocol.self]
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 20
        return AIService(
            apiKey: "test-key",
            baseURL: nil,
            model: model,
            session: URLSession(configuration: config)
        )
    }

    private func jsonBody(from request: URLRequest?) -> [String: Any]? {
        guard let data = request.flatMap({ AIServiceStubURLProtocol.bodyData(from: $0) }) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }

    private func doubleValue(_ value: Any?) -> Double? {
        if let double = value as? Double { return double }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }
}
