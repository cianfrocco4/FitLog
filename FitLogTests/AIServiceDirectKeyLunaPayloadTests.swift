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

struct AIServiceDirectKeyLunaPayloadTests {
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
        #expect((body["response_format"] as? [String: Any])?["type"] as? String == "json_object")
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
