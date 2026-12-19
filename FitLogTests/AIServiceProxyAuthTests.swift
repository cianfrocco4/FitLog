//
//  AIServiceProxyAuthTests.swift
//  FitLogTests
//
//  Proxy chat requests attach App Attest + telemetry headers. 401 attest_*
//  retries once with a fresh session; 401/403/429 never fall back to a second
//  unattested or non-streaming call.
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct AIServiceProxyAuthTests {
    let stubScope = AIServiceStubURLProtocolExclusiveScope()

    @Test func proxyCoachChat_attachesTelemetryAndAuthorizationHeaders() async throws {
        CloudAIUsageQuota.resetAll()

        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Hello")
        }

        let authorizer = FakeAttestAuthorizer(token: "session-jwt")
        let service = makeProxyService(authorizer: authorizer, rcUserID: "rc-live-user")
        let reply = try await service.coachChat(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        )
        #expect(reply == "Hello")
        #expect(AIServiceStubURLProtocol.requestCount == 1)

        let request = try #require(AIServiceStubURLProtocol.requests.first)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "coachChat")
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.clientVersionHeaderName) == FitLogProxyConfig.clientVersionHeaderValue)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.rcUserHeaderName) == "rc-live-user")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-jwt")
    }

    @Test func proxyCoachChat_omitsRCUserWhenUnavailable() async throws {
        CloudAIUsageQuota.resetAll()

        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Hello")
        }

        let service = makeProxyService(authorizer: FakeAttestAuthorizer(token: nil), rcUserID: nil)
        _ = try await service.coachChat(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        )

        let request = try #require(AIServiceStubURLProtocol.requests.first)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.rcUserHeaderName) == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "coachChat")
    }

    @Test func proxyFormTips_usesOtherKind() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Brace your core.")
        }

        let exercise = Exercise(
            id: UUID(),
            name: "Back Squat",
            description: "Barbell squat",
            targetedMuscles: [.quads]
        )
        _ = try await makeProxyService(authorizer: FakeAttestAuthorizer(token: "tok")).fetchFormTips(for: exercise)
        let request = try #require(AIServiceStubURLProtocol.requests.first)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "other")
    }

    @Test func proxyProgramCoachJSON_usesProgramGenerationKind() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: #"{"ok":true}"#)
        }

        _ = try await makeProxyService(authorizer: FakeAttestAuthorizer(token: "tok"))
            .performProgramCoachJSONRequest(system: "sys", user: "user")
        let request = try #require(AIServiceStubURLProtocol.requests.first)
        #expect(request.value(forHTTPHeaderField: FitLogProxyConfig.aiKindHeaderName) == "programGeneration")
    }

    @Test func proxy401AttestRequired_invalidatesAndRetriesOnce() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { request in
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer fresh-jwt" {
                return .jsonCompletion(content: "Recovered")
            }
            return .attestRequired()
        }

        let authorizer = FakeAttestAuthorizer(token: "stale-jwt", tokenAfterInvalidate: "fresh-jwt")
        let reply = try await makeProxyService(authorizer: authorizer).coachChat(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        )
        #expect(reply == "Recovered")
        #expect(AIServiceStubURLProtocol.requestCount == 2)
        let invalidateCount = await authorizer.invalidateCount
        #expect(invalidateCount == 1)
        #expect(AIServiceStubURLProtocol.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer stale-jwt")
        #expect(AIServiceStubURLProtocol.requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer fresh-jwt")
    }

    @Test func proxy401WithoutAttestCode_doesNotRetry() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .httpError(statusCode: 401, message: "Unauthorized")
        }

        let authorizer = FakeAttestAuthorizer(token: "session-jwt")
        do {
            _ = try await makeProxyService(authorizer: authorizer).coachChat(
                conversation: [("user", "Hi")],
                contextSnapshot: "snapshot"
            )
            Issue.record("Expected 401 to throw")
        } catch let error as AIServiceError {
            guard case .apiError(let status, _) = error else {
                Issue.record("Expected apiError, got \(error)")
                return
            }
            #expect(status == 401)
        }

        #expect(AIServiceStubURLProtocol.requestCount == 1)
        let invalidateCount = await authorizer.invalidateCount
        #expect(invalidateCount == 0)
    }

    @Test func proxy429QuotaExceeded_mapsToDailyLimitWithoutRetry() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .quotaExceeded()
        }

        do {
            _ = try await makeProxyService(authorizer: FakeAttestAuthorizer(token: "session-jwt")).coachChat(
                conversation: [("user", "Hi")],
                contextSnapshot: "snapshot"
            )
            Issue.record("Expected 429 to throw")
        } catch let error as AIServiceError {
            guard case .dailyLimitReached = error else {
                Issue.record("Expected dailyLimitReached, got \(error)")
                return
            }
        }

        #expect(AIServiceStubURLProtocol.requestCount == 1)
    }

    @Test func proxyStream401AttestRequired_retriesStreamingOnceWithoutNonStreamingFallback() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { request in
            let streaming = request.value(forHTTPHeaderField: "Accept")?.contains("text/event-stream") == true
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer fresh-jwt", streaming {
                return .sse(deltas: ["Retried stream."])
            }
            return .attestRequired()
        }

        let authorizer = FakeAttestAuthorizer(token: "stale-jwt", tokenAfterInvalidate: "fresh-jwt")
        var collected = ""
        for try await chunk in makeProxyService(authorizer: authorizer).coachChatStream(
            conversation: [("user", "Hi")],
            contextSnapshot: "snapshot"
        ) {
            collected += chunk
        }

        #expect(collected == "Retried stream.")
        #expect(AIServiceStubURLProtocol.requestCount == 2)
        let invalidateCount = await authorizer.invalidateCount
        #expect(invalidateCount == 1)
        for request in AIServiceStubURLProtocol.requests {
            #expect(request.value(forHTTPHeaderField: "Accept")?.contains("text/event-stream") == true)
            let body = try #require(jsonBody(from: request))
            #expect(body["stream"] as? Bool == true)
        }
    }

    @Test func proxyStream429_throwsDailyLimitWithoutRetryOrFallback() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .quotaExceeded()
        }

        do {
            for try await _ in makeProxyService(authorizer: FakeAttestAuthorizer(token: "session-jwt")).coachChatStream(
                conversation: [("user", "Hi")],
                contextSnapshot: "snapshot"
            ) {}
            Issue.record("Expected stream 429 to throw")
        } catch let error as AIServiceError {
            guard case .dailyLimitReached = error else {
                Issue.record("Expected dailyLimitReached, got \(error)")
                return
            }
        }

        #expect(AIServiceStubURLProtocol.requestCount == 1)
        let body = try #require(jsonBody(from: AIServiceStubURLProtocol.requests.first))
        #expect(body["stream"] as? Bool == true)
    }

    @Test func proxyStream403_doesNotRetryOrFallback() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .httpError(statusCode: 403, message: "forbidden")
        }

        do {
            for try await _ in makeProxyService(authorizer: FakeAttestAuthorizer(token: "session-jwt")).coachChatStream(
                conversation: [("user", "Hi")],
                contextSnapshot: "snapshot"
            ) {}
            Issue.record("Expected stream 403 to throw")
        } catch let error as AIServiceError {
            guard case .apiError(let status, _) = error else {
                Issue.record("Expected apiError, got \(error)")
                return
            }
            #expect(status == 403)
        }

        #expect(AIServiceStubURLProtocol.requestCount == 1)
    }

    @Test func attestUnauthorizedDetector_requiresAttestPrefix() {
        let attest = Data(#"{"error":{"code":"attest_required","message":"App Attest session required"}}"#.utf8)
        let unauthorized = Data(#"{"error":"Unauthorized"}"#.utf8)
        #expect(AIService.isAttestUnauthorized(statusCode: 401, data: attest))
        #expect(!AIService.isAttestUnauthorized(statusCode: 401, data: unauthorized))
        #expect(!AIService.isAttestUnauthorized(statusCode: 403, data: attest))
        #expect(AIService.proxyErrorCode(from: attest) == "attest_required")
    }

    // MARK: - Helpers

    private func makeProxyService(
        authorizer: FakeAttestAuthorizer,
        rcUserID: String? = nil
    ) -> AIService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AIServiceStubURLProtocol.self]
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        return AIService(
            apiKey: nil,
            baseURL: "https://proxy.example.com",
            model: "gpt-test",
            session: URLSession(configuration: config),
            attestAuthorizer: authorizer,
            rcUserIDProvider: { rcUserID }
        )
    }

    private func jsonBody(from request: URLRequest?) -> [String: Any]? {
        guard let data = request.flatMap({ AIServiceStubURLProtocol.bodyData(from: $0) }) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

actor FakeAttestAuthorizer: AppAttestAuthorizing {
    private var token: String?
    private let tokenAfterInvalidate: String?
    private(set) var invalidateCount = 0

    init(token: String?, tokenAfterInvalidate: String? = nil) {
        self.token = token
        self.tokenAfterInvalidate = tokenAfterInvalidate
    }

    func authorizationHeaders() async -> [String: String] {
        guard let token, !token.isEmpty else { return [:] }
        return ["Authorization": "Bearer \(token)"]
    }

    func invalidateSession() async {
        invalidateCount += 1
        if let tokenAfterInvalidate {
            token = tokenAfterInvalidate
        }
    }
}
