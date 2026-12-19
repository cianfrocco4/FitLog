//
//  FitLogProxyConfigTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct FitLogProxyConfigTests {

    @Test func videoStreamHeaders_proxyMode_usesSharedSecret() {
        let headers = FitLogProxyConfig.videoStreamHeaders(
            usesProxy: true,
            proxySharedSecret: "abc123",
            muscleWikiAPIKey: "mw_should_not_leak"
        )
        #expect(headers == [FitLogProxyConfig.proxySecretHeaderName: "abc123"])
    }

    @Test func videoStreamHeaders_proxyMode_emptyWithoutSecret() {
        let headers = FitLogProxyConfig.videoStreamHeaders(
            usesProxy: true,
            proxySharedSecret: "  ",
            muscleWikiAPIKey: "mw_key"
        )
        #expect(headers.isEmpty)
    }

    @Test func videoStreamHeaders_directMode_usesMuscleWikiKey() {
        let headers = FitLogProxyConfig.videoStreamHeaders(
            usesProxy: false,
            proxySharedSecret: "abc123",
            muscleWikiAPIKey: "mw_live"
        )
        #expect(headers == [FitLogProxyConfig.muscleWikiAPIKeyHeaderName: "mw_live"])
    }

    @Test func videoStreamHeaders_directMode_emptyWithoutKey() {
        let headers = FitLogProxyConfig.videoStreamHeaders(
            usesProxy: false,
            proxySharedSecret: "abc123",
            muscleWikiAPIKey: nil
        )
        #expect(headers.isEmpty)
    }

    @Test func clientVersionHeaderValue_combinesShortVersionAndBuild() {
        #expect(FitLogProxyConfig.clientVersionHeaderValue(shortVersion: "1.1", build: "42") == "1.1 (42)")
        #expect(FitLogProxyConfig.clientVersionHeaderValue(shortVersion: "1.1", build: "  ") == "1.1")
        #expect(FitLogProxyConfig.clientVersionHeaderValue(shortVersion: nil, build: "7") == "7")
        #expect(FitLogProxyConfig.clientVersionHeaderValue(shortVersion: nil, build: nil) == "unknown")
    }

    @Test func applyAIProxyHeaders_setsKindVersionRCUserAndAuthorization() {
        FitLogProxyConfig.setRevenueCatUserID("rc-user-123")
        defer { FitLogProxyConfig.setRevenueCatUserID(nil) }

        var request = URLRequest(url: URL(string: "https://proxy.example.com/v1/chat/completions")!)
        FitLogProxyConfig.applyAIProxyHeaders(
            to: &request,
            kind: .coachChat,
            authorizationHeaders: ["Authorization": "Bearer session-jwt"],
            clientVersion: "1.1 (9)",
            rcUserID: "rc-user-123"
        )

        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "coachChat")
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.clientVersionHeaderName) == "1.1 (9)")
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.rcUserHeaderName) == "rc-user-123")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-jwt")
    }

    @Test func applyAIProxyHeaders_omitsEmptyRCUserAndAuthorization() {
        var request = URLRequest(url: URL(string: "https://proxy.example.com/v1/chat/completions")!)
        FitLogProxyConfig.applyAIProxyHeaders(
            to: &request,
            kind: .programGeneration,
            authorizationHeaders: [:],
            clientVersion: "1.1 (9)",
            rcUserID: "   "
        )

        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "programGeneration")
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.clientVersionHeaderName) == "1.1 (9)")
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.rcUserHeaderName) == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func applyAIProxyHeaders_otherKindMatchesServerAllowList() {
        var request = URLRequest(url: URL(string: "https://proxy.example.com/v1/chat/completions")!)
        FitLogProxyConfig.applyAIProxyHeaders(
            to: &request,
            kind: .other,
            clientVersion: "1.1 (1)"
        )
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "other")
    }
}
