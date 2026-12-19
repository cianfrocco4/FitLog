//
//  AppAttestClientTests.swift
//  FitLogTests
//

import CryptoKit
import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct AppAttestClientTests {

    @Test func unsupportedDevice_returnsEmptyHeadersWithoutNetwork() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = { _ in
            Issue.record("Unsupported devices must not call the attest proxy")
            return .httpError(statusCode: 500, message: "should not run")
        }

        let service = FakeAppAttestService()
        service.isSupported = false
        let client = makeClient(service: service)

        let headers = await client.authorizationHeaders()
        #expect(headers.isEmpty)
        #expect(AppAttestStubURLProtocol.requestCount == 0)
        #expect(service.generateKeyCount == 0)
    }

    @Test func firstRun_attestsVerifiesAssertsAndCachesSessionJWT() async throws {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let service = FakeAppAttestService()
        let keychain = MemoryAppAttestKeychain()
        let client = makeClient(service: service, keychain: keychain)

        let headers = await client.authorizationHeaders()
        #expect(headers["Authorization"] == "Bearer session-jwt-1")
        #expect(keychain.loadKeyId() == "attest-key-1")
        #expect(service.generateKeyCount == 1)
        #expect(service.attestKeyCount == 1)
        #expect(service.generateAssertionCount == 1)

        let paths = AppAttestStubURLProtocol.requests.compactMap(\.url?.path)
        #expect(paths == [
            "/v1/attest/challenge",
            "/v1/attest/verify",
            "/v1/attest/challenge",
            "/v1/attest/session",
        ])

        let challengeBodies = AppAttestStubURLProtocol.jsonBodies(forPath: "/v1/attest/challenge")
        #expect(challengeBodies.count == 2)
        #expect(challengeBodies[0]["purpose"] as? String == "attest")
        #expect(challengeBodies[1]["purpose"] as? String == "assert")

        let verifyBody = try #require(AppAttestStubURLProtocol.jsonBodies(forPath: "/v1/attest/verify").first)
        #expect(verifyBody["keyId"] as? String == "attest-key-1")
        #expect(verifyBody["challenge"] as? String == "challenge-attest")
        #expect(verifyBody["attestation"] as? String == Data("attestation-bytes".utf8).base64EncodedString())

        let sessionBody = try #require(AppAttestStubURLProtocol.jsonBodies(forPath: "/v1/attest/session").first)
        #expect(sessionBody["keyId"] as? String == "attest-key-1")
        #expect(sessionBody["challenge"] as? String == "challenge-assert")
        #expect(sessionBody["assertion"] as? String == Data("assertion-bytes".utf8).base64EncodedString())

        let expectedAttestHash = Data(SHA256.hash(data: Data("challenge-attest".utf8)))
        let expectedAssertHash = Data(SHA256.hash(data: Data("challenge-assert".utf8)))
        #expect(service.lastAttestHash == expectedAttestHash)
        #expect(service.lastAssertionHash == expectedAssertHash)

        let secret = AppAttestStubURLProtocol.requests.first?.value(forHTTPHeaderField: "X-FitLog-Proxy-Secret")
        #expect(secret == "test-proxy-secret")
    }

    @Test func cachedJWT_isReusedWithoutHittingSessionAgain() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let client = makeClient()
        let first = await client.authorizationHeaders()
        #expect(first["Authorization"] == "Bearer session-jwt-1")
        let countAfterFirst = AppAttestStubURLProtocol.requestCount

        let second = await client.authorizationHeaders()
        #expect(second["Authorization"] == "Bearer session-jwt-1")
        #expect(AppAttestStubURLProtocol.requestCount == countAfterFirst)
        #expect(AppAttestStubURLProtocol.requests.filter { $0.url?.path == "/v1/attest/session" }.count == 1)
    }

    @Test func expiredJWT_triggersFreshAssertionAndSession() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let clock = MutableAppAttestClock(now: Date(timeIntervalSince1970: 1_000_000))
        let keychain = MemoryAppAttestKeychain()
        let client = makeClient(keychain: keychain, clock: clock)

        let first = await client.authorizationHeaders()
        #expect(first["Authorization"] == "Bearer session-jwt-1")

        clock.now = clock.now.addingTimeInterval(15 * 60 - 30)
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler(sessionToken: "session-jwt-2")

        let refreshed = await client.authorizationHeaders()
        #expect(refreshed["Authorization"] == "Bearer session-jwt-2")
        #expect(AppAttestStubURLProtocol.requests.filter { $0.url?.path == "/v1/attest/session" }.count == 2)
        #expect(keychain.loadKeyId() == "attest-key-1")
    }

    @Test func invalidateSession_forcesFreshAssertionWithoutReattesting() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let service = FakeAppAttestService()
        let keychain = MemoryAppAttestKeychain()
        let client = makeClient(service: service, keychain: keychain)

        _ = await client.authorizationHeaders()
        await client.invalidateSession()

        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler(sessionToken: "session-jwt-2")
        let headers = await client.authorizationHeaders()
        #expect(headers["Authorization"] == "Bearer session-jwt-2")
        #expect(service.generateKeyCount == 1)
        #expect(service.attestKeyCount == 1)
        #expect(service.generateAssertionCount == 2)
        #expect(keychain.loadKeyId() == "attest-key-1")
    }

    @Test func unknownKeyOnSession_reattestsAndReturnsNewJWT() async {
        AppAttestStubURLProtocol.reset()
        let keychain = MemoryAppAttestKeychain()
        try? keychain.saveKeyId("stale-key")

        AppAttestStubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/v1/attest/challenge" {
                let purpose = AppAttestStubURLProtocol.purpose(from: request)
                if purpose == "assert", AppAttestStubURLProtocol.challengeCount(purpose: "assert") == 1 {
                    return .json(["challenge": "challenge-assert-stale", "expiresIn": 300])
                }
                if purpose == "attest" {
                    return .json(["challenge": "challenge-attest", "expiresIn": 300])
                }
                return .json(["challenge": "challenge-assert", "expiresIn": 300])
            }
            if path == "/v1/attest/session" {
                let body = AppAttestStubURLProtocol.jsonBody(from: request)
                if body?["keyId"] as? String == "stale-key" {
                    return .httpError(statusCode: 400, message: "Unknown keyId")
                }
                return .json([
                    "token": "session-jwt-reattest",
                    "tokenType": "Bearer",
                    "expiresIn": 900,
                    "install": "abcdabcdabcdabcd",
                ])
            }
            if path == "/v1/attest/verify" {
                return .json(["ok": true, "keyId": "attest-key-1"])
            }
            return .httpError(statusCode: 404, message: "unexpected \(path)")
        }

        let service = FakeAppAttestService()
        let client = makeClient(service: service, keychain: keychain)
        let headers = await client.authorizationHeaders()
        #expect(headers["Authorization"] == "Bearer session-jwt-reattest")
        #expect(keychain.loadKeyId() == "attest-key-1")
        #expect(service.generateKeyCount == 1)
    }

    @Test func networkFailure_fallsBackToEmptyHeaders() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = { _ in
            .httpError(statusCode: 500, message: "attest unavailable")
        }

        let headers = await makeClient().authorizationHeaders()
        #expect(headers.isEmpty)
    }

    @Test func attestationFailure_fallsBackToEmptyHeaders() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let service = FakeAppAttestService()
        service.attestKeyError = URLError(.cannotConnectToHost)
        let headers = await makeClient(service: service).authorizationHeaders()
        #expect(headers.isEmpty)
    }

    @Test func transientAssertionFailure_keepsAttestedKey() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let service = FakeAppAttestService()
        let keychain = MemoryAppAttestKeychain()
        try? keychain.saveKeyId("attest-key-1")
        service.generateAssertionError = URLError(.timedOut)

        let headers = await makeClient(service: service, keychain: keychain).authorizationHeaders()
        #expect(headers.isEmpty)
        #expect(keychain.loadKeyId() == "attest-key-1")
        #expect(service.generateKeyCount == 0)
        #expect(service.attestKeyCount == 0)
    }

    @Test func concurrentFetches_coalesceIntoOneSessionRequest() async {
        AppAttestStubURLProtocol.reset()
        AppAttestStubURLProtocol.handler = AppAttestStubURLProtocol.happyPathHandler()

        let client = makeClient()
        async let first = client.authorizationHeaders()
        async let second = client.authorizationHeaders()
        let results = await (first, second)
        #expect(results.0["Authorization"] == "Bearer session-jwt-1")
        #expect(results.1["Authorization"] == "Bearer session-jwt-1")
        #expect(AppAttestStubURLProtocol.requests.filter { $0.url?.path == "/v1/attest/session" }.count == 1)
    }

    // MARK: - Helpers

    private func makeClient(
        service: FakeAppAttestService = FakeAppAttestService(),
        keychain: MemoryAppAttestKeychain = MemoryAppAttestKeychain(),
        clock: MutableAppAttestClock = MutableAppAttestClock(now: Date())
    ) -> AppAttestClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AppAttestStubURLProtocol.self]
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        return AppAttestClient(
            service: service,
            keychain: keychain,
            session: URLSession(configuration: config),
            clock: clock,
            baseURLProvider: { "https://proxy.example.com" },
            secretProvider: { "test-proxy-secret" }
        )
    }
}

final class FakeAppAttestService: AppAttestServiceProtocol, @unchecked Sendable {
    var isSupported = true
    var generateKeyCount = 0
    var attestKeyCount = 0
    var generateAssertionCount = 0
    var lastAttestHash: Data?
    var lastAssertionHash: Data?
    var attestKeyError: Error?
    var generateAssertionError: Error?

    func generateKey() async throws -> String {
        generateKeyCount += 1
        return "attest-key-1"
    }

    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        attestKeyCount += 1
        lastAttestHash = clientDataHash
        if let attestKeyError { throw attestKeyError }
        return Data("attestation-bytes".utf8)
    }

    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        generateAssertionCount += 1
        lastAssertionHash = clientDataHash
        if let generateAssertionError { throw generateAssertionError }
        return Data("assertion-bytes".utf8)
    }
}

final class MemoryAppAttestKeychain: AppAttestKeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storedKeyId: String?

    func loadKeyId() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storedKeyId
    }

    func saveKeyId(_ keyId: String) throws {
        lock.lock()
        storedKeyId = keyId
        lock.unlock()
    }

    func deleteKeyId() throws {
        lock.lock()
        storedKeyId = nil
        lock.unlock()
    }
}

final class MutableAppAttestClock: AppAttestClock, @unchecked Sendable {
    private let lock = NSLock()
    private var storedNow: Date

    init(now: Date) {
        storedNow = now
    }

    var now: Date {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storedNow
        }
        set {
            lock.lock()
            storedNow = newValue
            lock.unlock()
        }
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return storedNow
    }
}

final class AppAttestStubURLProtocol: URLProtocol {
    struct StubResponse {
        var statusCode: Int
        var headers: [String: String]
        var body: Data

        static func json(_ object: [String: Any], statusCode: Int = 200) -> StubResponse {
            let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
            return StubResponse(
                statusCode: statusCode,
                headers: ["Content-Type": "application/json"],
                body: data
            )
        }

        static func httpError(statusCode: Int, message: String) -> StubResponse {
            let payload = #"{"error":"\#(message)"}"#
            return StubResponse(
                statusCode: statusCode,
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

    static func happyPathHandler(sessionToken: String = "session-jwt-1") -> (URLRequest) -> StubResponse {
        { request in
            let path = request.url?.path ?? ""
            if path == "/v1/attest/challenge" {
                let purpose = purpose(from: request) ?? ""
                let challenge = purpose == "attest" ? "challenge-attest" : "challenge-assert"
                return .json(["challenge": challenge, "expiresIn": 300])
            }
            if path == "/v1/attest/verify" {
                return .json(["ok": true, "keyId": "attest-key-1"])
            }
            if path == "/v1/attest/session" {
                return .json([
                    "token": sessionToken,
                    "tokenType": "Bearer",
                    "expiresIn": 900,
                    "install": "abcdabcdabcdabcd",
                ])
            }
            return .httpError(statusCode: 404, message: "unexpected \(path)")
        }
    }

    static func purpose(from request: URLRequest) -> String? {
        jsonBody(from: request)?["purpose"] as? String
    }

    static func challengeCount(purpose: String) -> Int {
        requests.filter { $0.url?.path == "/v1/attest/challenge" && Self.purpose(from: $0) == purpose }.count
    }

    static func jsonBodies(forPath path: String) -> [[String: Any]] {
        requests.compactMap { request in
            guard request.url?.path == path else { return nil }
            return jsonBody(from: request)
        }
    }

    static func jsonBody(from request: URLRequest) -> [String: Any]? {
        guard let data = bodyData(from: request) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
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
