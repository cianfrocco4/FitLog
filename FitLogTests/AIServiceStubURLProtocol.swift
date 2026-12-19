//
//  AIServiceStubURLProtocol.swift
//  FitLogTests
//

import Foundation

/// Serializes suites that share `AIServiceStubURLProtocol` process-wide state.
final class AIServiceStubURLProtocolExclusiveScope: @unchecked Sendable {
    init() {
        AIServiceStubURLProtocol.beginExclusiveTest()
    }

    deinit {
        AIServiceStubURLProtocol.endExclusiveTest()
    }
}

final class AIServiceStubURLProtocol: URLProtocol {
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

        static func attestRequired() -> StubResponse {
            let payload = #"{"error":{"code":"attest_required","message":"App Attest session required"}}"#
            return StubResponse(
                statusCode: 401,
                headers: ["Content-Type": "application/json"],
                body: Data(payload.utf8)
            )
        }

        static func quotaExceeded(kind: String = "coachChat") -> StubResponse {
            let payload = #"{"error":{"code":"quota_exceeded","kind":"\#(kind)","resetAt":"2026-12-20T00:00:00.000Z"}}"#
            return StubResponse(
                statusCode: 429,
                headers: ["Content-Type": "application/json", "Retry-After": "3600"],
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
    /// Semaphore so async tests can acquire on one thread and release on another after `await`.
    private static let exclusiveSemaphore = DispatchSemaphore(value: 1)
    private static var storedHandler: ((URLRequest) -> StubResponse)?
    private static var storedRequests: [URLRequest] = []

    static func beginExclusiveTest() {
        exclusiveSemaphore.wait()
        reset()
    }

    static func endExclusiveTest() {
        reset()
        exclusiveSemaphore.signal()
    }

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
