//
//  AIServiceStreamingTests.swift
//  FitLogTests
//
//  Coach streaming must not retry non-200 HTTP responses, and streamed
//  requests must include the same action-card system suffix as structured chat.
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct AIServiceStreamingTests {

    @Test func streamHTTP429_throwsDailyLimitWithoutRetry() async throws {
        try await assertStreamingHTTPErrorDoesNotRetry(statusCode: 429) { error in
            guard case AIServiceError.dailyLimitReached = error else {
                Issue.record("Expected dailyLimitReached, got \(error)")
                return
            }
        }
    }

    @Test func streamHTTP401_throwsAPIErrorWithoutRetry() async throws {
        try await assertStreamingHTTPErrorDoesNotRetry(statusCode: 401) { error in
            expectAPIError(error, statusCode: 401)
        }
    }

    @Test func streamHTTP403_throwsAPIErrorWithoutRetry() async throws {
        try await assertStreamingHTTPErrorDoesNotRetry(statusCode: 403) { error in
            expectAPIError(error, statusCode: 403)
        }
    }

    @Test func streamHTTP400_throwsAPIErrorWithoutRetry() async throws {
        try await assertStreamingHTTPErrorDoesNotRetry(statusCode: 400) { error in
            expectAPIError(error, statusCode: 400)
        }
    }

    @Test func streamHTTP500_throwsAPIErrorWithoutRetry() async throws {
        try await assertStreamingHTTPErrorDoesNotRetry(statusCode: 500) { error in
            expectAPIError(error, statusCode: 500)
        }
    }

    @Test func coachChatStream_systemMessageIncludesStructuredSuffix() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .sse(deltas: ["Keep bracing."])
        }

        let service = makeService()
        let snapshot = "Recent sessions: Push A"
        let collected = try await collectStream(
            service.coachChatStream(
                conversation: [("user", "How should I squat?")],
                contextSnapshot: snapshot
            )
        )

        #expect(collected == "Keep bracing.")
        #expect(AIServiceStubURLProtocol.requestCount == 1)

        let streamSystem = try #require(systemMessage(from: AIServiceStubURLProtocol.requests.first))
        #expect(streamSystem.contains(AIService.coachChatStructuredSuffix))
        #expect(streamSystem.contains("Valid action kinds: openProgramBuilder, openPlanTab, openHomeTab."))

        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .jsonCompletion(content: "Keep bracing.")
        }
        _ = try await service.coachChat(
            conversation: [("user", "How should I squat?")],
            contextSnapshot: snapshot,
            includeStructuredActions: true
        )
        let structuredSystem = try #require(systemMessage(from: AIServiceStubURLProtocol.requests.first))
        #expect(streamSystem == structuredSystem)
        #expect(
            streamSystem == AIService.coachChatSystemContent(
                contextSnapshot: snapshot,
                includeStructuredActions: true
            )
        )
    }

    @Test func streamedActionCardJSON_parsesWithoutLeakingFenceIntoVisibleText() {
        let streamed = """
        Keep the same squat depth.

        ```json
        {
          "reply": "Keep the same squat depth.",
          "actions": [
            { "kind": "openPlanTab", "title": "Open plan", "detail": "Review today's session" }
          ]
        }
        ```
        """
        let visibleWhileStreaming = AIService.stripPartialCoachJSONFenceForDisplay(streamed)
        #expect(visibleWhileStreaming == "Keep the same squat depth.")
        #expect(!visibleWhileStreaming.contains("```json"))

        let parsed = AIService.parseStructuredCoachResponse(streamed)
        #expect(parsed.reply == "Keep the same squat depth.")
        #expect(parsed.actions.count == 1)
        #expect(parsed.actions.first?.kind == .openPlanTab)
    }

    @Test func emptySuccessfulStream_fallsBackToNonStreamingOnce() async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { request in
            if request.value(forHTTPHeaderField: "Accept")?.contains("text/event-stream") == true {
                return .emptySSE
            }
            return .jsonCompletion(content: "Fallback reply.")
        }

        let collected = try await collectStream(
            makeService().coachChatStream(
                conversation: [("user", "Hello")],
                contextSnapshot: "snapshot"
            )
        )

        #expect(collected == "Fallback reply.")
        #expect(AIServiceStubURLProtocol.requestCount == 2)
        let firstBody = try #require(jsonBody(from: AIServiceStubURLProtocol.requests.first))
        let secondBody = try #require(jsonBody(from: AIServiceStubURLProtocol.requests.last))
        #expect(firstBody["stream"] as? Bool == true)
        #expect(secondBody["stream"] as? Bool != true)
    }

    // MARK: - Helpers

    private func assertStreamingHTTPErrorDoesNotRetry(
        statusCode: Int,
        expectError: (Error) -> Void
    ) async throws {
        CloudAIUsageQuota.resetAll()
        AIServiceStubURLProtocol.reset()
        AIServiceStubURLProtocol.handler = { _ in
            .httpError(
                statusCode: statusCode,
                message: "upstream \(statusCode)"
            )
        }

        do {
            _ = try await collectStream(
                makeService().coachChatStream(
                    conversation: [("user", "Hello")],
                    contextSnapshot: "snapshot"
                )
            )
            Issue.record("Expected coachChatStream to throw for HTTP \(statusCode)")
        } catch {
            expectError(error)
        }

        #expect(AIServiceStubURLProtocol.requestCount == 1)
        let body = try #require(jsonBody(from: AIServiceStubURLProtocol.requests.first))
        #expect(body["stream"] as? Bool == true)
    }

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

    private func expectAPIError(_ error: Error, statusCode: Int) {
        guard case let AIServiceError.apiError(code, message) = error else {
            Issue.record("Expected apiError(\(statusCode)), got \(error)")
            return
        }
        #expect(code == statusCode)
        #expect(message.contains("upstream \(statusCode)"))
    }

    private func systemMessage(from request: URLRequest?) -> String? {
        guard let messages = jsonBody(from: request)?["messages"] as? [[String: Any]] else { return nil }
        return messages.first?["content"] as? String
    }

    private func jsonBody(from request: URLRequest?) -> [String: Any]? {
        guard let data = request.flatMap({ AIServiceStubURLProtocol.bodyData(from: $0) }) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

private final class AIServiceStubURLProtocol: URLProtocol {
    struct StubResponse {
        var statusCode: Int
        var headers: [String: String]
        var body: Data

        static func httpError(statusCode: Int, message: String) -> StubResponse {
            let payload = #"{"error":{"message":"\#(message)"}}"#
            return StubResponse(
                statusCode: statusCode,
                headers: ["Content-Type": "application/json"],
                body: Data(payload.utf8)
            )
        }

        static func sse(deltas: [String]) -> StubResponse {
            var lines: [String] = []
            for delta in deltas {
                let escaped = delta
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                lines.append(#"data: {"choices":[{"delta":{"content":"\#(escaped)"}}]}"#)
            }
            lines.append("data: [DONE]")
            let body = lines.joined(separator: "\n") + "\n"
            return StubResponse(
                statusCode: 200,
                headers: ["Content-Type": "text/event-stream"],
                body: Data(body.utf8)
            )
        }

        static var emptySSE: StubResponse {
            StubResponse(
                statusCode: 200,
                headers: ["Content-Type": "text/event-stream"],
                body: Data("data: [DONE]\n".utf8)
            )
        }

        static func jsonCompletion(content: String) -> StubResponse {
            let escaped = content
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let payload = #"{"choices":[{"message":{"content":"\#(escaped)"}}]}"#
            return StubResponse(
                statusCode: 200,
                headers: ["Content-Type": "application/json"],
                body: Data(payload.utf8)
            )
        }
    }

    private static let lock = NSLock()
    private static var storedHandler: ((URLRequest) -> StubResponse)?
    private static var storedRequests: [URLRequest] = []

    static var handler: ((URLRequest) -> StubResponse)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storedHandler
        }
        set {
            lock.lock()
            storedHandler = newValue
            lock.unlock()
        }
    }

    static var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return storedRequests
    }

    static var requestCount: Int { requests.count }

    static func reset() {
        lock.lock()
        storedHandler = nil
        storedRequests = []
        lock.unlock()
    }

    static func bodyData(from request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let client else { return }
        var recorded = request
        if recorded.httpBody == nil, let body = Self.bodyData(from: request) {
            recorded.httpBody = body
        }

        Self.lock.lock()
        Self.storedRequests.append(recorded)
        let handler = Self.storedHandler
        Self.lock.unlock()

        guard let handler else {
            client.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let stub = handler(recorded)
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: stub.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
              ) else {
            client.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client.urlProtocol(self, didLoad: stub.body)
        client.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
