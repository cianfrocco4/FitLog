//
//  OpenAIConfigTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct OpenAIConfigTests {
    @Test func aiModelDefaultsToGpt6LunaWhenUnset() {
        let env = ProcessInfo.processInfo.environment["FITLOG_AI_MODEL"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let plist = ((Bundle.main.object(forInfoDictionaryKey: "FITLOG_AI_MODEL") as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if env.isEmpty && plist.isEmpty {
            #expect(OpenAIConfig.aiModel == "gpt-6-luna")
        } else if !env.isEmpty {
            #expect(OpenAIConfig.aiModel == env)
        } else {
            #expect(OpenAIConfig.aiModel == plist)
        }
    }

    @Test func modelUsesLunaChatParams_matchesBaseAndDatedSnapshots() {
        #expect(OpenAIConfig.modelUsesLunaChatParams("gpt-6-luna"))
        #expect(OpenAIConfig.modelUsesLunaChatParams(" GPT-6-LUNA "))
        #expect(OpenAIConfig.modelUsesLunaChatParams("gpt-6-luna-2026-09-22"))
        #expect(!OpenAIConfig.modelUsesLunaChatParams("gpt-4o-mini"))
        #expect(!OpenAIConfig.modelUsesLunaChatParams("gpt-5-mini"))
        #expect(!OpenAIConfig.modelUsesLunaChatParams("gpt-6-lunafoo"))
    }
}
