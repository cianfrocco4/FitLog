//
//  AppAttestClient.swift
//  FitLog
//
//  App Attest session client for the AI proxy. Simulator, unit tests, and
//  unsupported devices return no Authorization header so ATTEST_MODE=report
//  and local development keep working.
//

import CryptoKit
import Foundation
import Security

#if canImport(DeviceCheck)
import DeviceCheck
#endif

// MARK: - Protocols

protocol AppAttestServiceProtocol: Sendable {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data
}

protocol AppAttestKeychainStoring: Sendable {
    func loadKeyId() -> String?
    func saveKeyId(_ keyId: String) throws
    func deleteKeyId() throws
}

protocol AppAttestClock: Sendable {
    func now() -> Date
}

protocol AppAttestAuthorizing: Sendable {
    func authorizationHeaders() async -> [String: String]
    func invalidateSession() async
}

struct SystemAppAttestClock: AppAttestClock {
    func now() -> Date { Date() }
}

// MARK: - Live DeviceCheck wrapper

final class LiveAppAttestService: AppAttestServiceProtocol, @unchecked Sendable {
    #if canImport(DeviceCheck)
    private let service: DCAppAttestService

    init(service: DCAppAttestService = .shared) {
        self.service = service
    }

    var isSupported: Bool { service.isSupported }

    func generateKey() async throws -> String {
        try await service.generateKey()
    }

    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await service.attestKey(keyId, clientDataHash: clientDataHash)
    }

    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await service.generateAssertion(keyId, clientDataHash: clientDataHash)
    }
    #else
    var isSupported: Bool { false }

    func generateKey() async throws -> String {
        throw AppAttestClientError.unsupported
    }

    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        throw AppAttestClientError.unsupported
    }

    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        throw AppAttestClientError.unsupported
    }
    #endif
}

// MARK: - Keychain

struct AppAttestKeychainStore: AppAttestKeychainStoring {
    static let serviceName = "com.acianfrocco.FitLog.appattest"
    static let accountName = "keyId"

    func loadKeyId() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.serviceName,
            kSecAttrAccount as String: Self.accountName,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        let value = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    func saveKeyId(_ keyId: String) throws {
        let trimmed = keyId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            throw AppAttestClientError.keychain
        }
        try deleteKeyId()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.serviceName,
            kSecAttrAccount as String: Self.accountName,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AppAttestClientError.keychain
        }
    }

    func deleteKeyId() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.serviceName,
            kSecAttrAccount as String: Self.accountName,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AppAttestClientError.keychain
        }
    }
}

// MARK: - Errors

enum AppAttestClientError: Error, Equatable {
    case unsupported
    case missingBaseURL
    case invalidResponse
    case httpStatus(Int, String)
    case unknownKey
    case keychain
}

// MARK: - Client

actor AppAttestClient: AppAttestAuthorizing {
    static let shared = AppAttestClient()

    static let refreshSkew: TimeInterval = 60
    static let defaultExpiresIn: TimeInterval = 15 * 60

    private let service: any AppAttestServiceProtocol
    private let keychain: any AppAttestKeychainStoring
    private let session: URLSession
    private let clock: any AppAttestClock
    private let baseURLProvider: @Sendable () -> String?
    private let secretProvider: @Sendable () -> String?

    private var cachedToken: String?
    private var cachedExpiry: Date?
    private var inFlightRefresh: Task<[String: String], Never>?

    init(
        service: any AppAttestServiceProtocol = LiveAppAttestService(),
        keychain: any AppAttestKeychainStoring = AppAttestKeychainStore(),
        session: URLSession = .shared,
        clock: any AppAttestClock = SystemAppAttestClock(),
        baseURLProvider: @escaping @Sendable () -> String? = { OpenAIConfig.aiBaseURL },
        secretProvider: @escaping @Sendable () -> String? = { FitLogProxyConfig.sharedSecret }
    ) {
        self.service = service
        self.keychain = keychain
        self.session = session
        self.clock = clock
        self.baseURLProvider = baseURLProvider
        self.secretProvider = secretProvider
    }

    /// Returns `Authorization: Bearer <jwt>` when a session is available.
    /// Unsupported devices, missing proxy URL, and attestation/network failures return `[:]`.
    func authorizationHeaders() async -> [String: String] {
        guard service.isSupported else { return [:] }
        guard resolvedBaseURL() != nil else { return [:] }

        if let headers = cachedAuthorizationHeaders() {
            return headers
        }

        if let inFlightRefresh {
            return await inFlightRefresh.value
        }

        let task = Task { await self.refreshAuthorizationHeaders() }
        inFlightRefresh = task
        let headers = await task.value
        inFlightRefresh = nil
        return headers
    }

    /// Drops the in-memory session JWT so the next request asserts a fresh token.
    func invalidateSession() async {
        cachedToken = nil
        cachedExpiry = nil
    }

    /// Clears the cached JWT and the persisted App Attest key so the next request re-attests.
    func invalidateAttestation() async {
        await invalidateSession()
        try? keychain.deleteKeyId()
    }

    // MARK: - Session cache

    private func cachedAuthorizationHeaders() -> [String: String]? {
        guard let token = cachedToken, let expiry = cachedExpiry else { return nil }
        let refreshAt = expiry.addingTimeInterval(-Self.refreshSkew)
        guard clock.now() < refreshAt else { return nil }
        return ["Authorization": "Bearer \(token)"]
    }

    private func refreshAuthorizationHeaders() async -> [String: String] {
        do {
            try await ensureAttestedKey()
            try await acquireSession()
            if let headers = cachedAuthorizationHeaders() {
                return headers
            }
            // Token was issued but already inside the skew window; still return it.
            if let token = cachedToken {
                return ["Authorization": "Bearer \(token)"]
            }
            return [:]
        } catch AppAttestClientError.unknownKey {
            try? keychain.deleteKeyId()
            cachedToken = nil
            cachedExpiry = nil
            do {
                try await attestNewKey()
                try await acquireSession()
                if let token = cachedToken {
                    return ["Authorization": "Bearer \(token)"]
                }
                return [:]
            } catch {
                return [:]
            }
        } catch {
            return [:]
        }
    }

    // MARK: - Attest / assert

    private func ensureAttestedKey() async throws {
        if let existing = keychain.loadKeyId(), !existing.isEmpty {
            return
        }
        try await attestNewKey()
    }

    private func attestNewKey() async throws {
        let keyId = try await service.generateKey()
        let challenge = try await requestChallenge(purpose: "attest")
        let clientDataHash = Self.clientDataHash(forChallenge: challenge)
        let attestation = try await service.attestKey(keyId, clientDataHash: clientDataHash)
        try await verifyAttestation(
            keyId: keyId,
            attestation: attestation,
            challenge: challenge
        )
        try keychain.saveKeyId(keyId)
    }

    private func acquireSession() async throws {
        guard let keyId = keychain.loadKeyId(), !keyId.isEmpty else {
            throw AppAttestClientError.unknownKey
        }
        let challenge = try await requestChallenge(purpose: "assert")
        let clientDataHash = Self.clientDataHash(forChallenge: challenge)
        let assertion: Data
        do {
            assertion = try await service.generateAssertion(keyId, clientDataHash: clientDataHash)
        } catch {
            if Self.isInvalidAppAttestKey(error) {
                throw AppAttestClientError.unknownKey
            }
            throw error
        }
        let session = try await requestSession(
            keyId: keyId,
            assertion: assertion,
            challenge: challenge
        )
        cachedToken = session.token
        let ttl = TimeInterval(session.expiresIn ?? Int(Self.defaultExpiresIn))
        cachedExpiry = clock.now().addingTimeInterval(max(ttl, 1))
    }

    /// Server hashes the UTF-8 challenge string it issued (base64url text), not the decoded bytes.
    static func clientDataHash(forChallenge challenge: String) -> Data {
        Data(SHA256.hash(data: Data(challenge.utf8)))
    }

    // MARK: - HTTP

    private func resolvedBaseURL() -> String? {
        let raw = baseURLProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? nil : raw
    }

    private func attestURL(_ path: String) throws -> URL {
        guard let base = resolvedBaseURL(),
              let url = URL(string: base)?.appending(path: path) else {
            throw AppAttestClientError.missingBaseURL
        }
        return url
    }

    private func requestChallenge(purpose: String) async throws -> String {
        let body = try JSONEncoder().encode(ChallengeRequest(purpose: purpose))
        let (data, http) = try await post(path: "v1/attest/challenge", body: body)
        guard http.statusCode == 200 else {
            throw AppAttestClientError.httpStatus(http.statusCode, Self.errorText(from: data))
        }
        let decoded = try JSONDecoder().decode(ChallengeResponse.self, from: data)
        let challenge = decoded.challenge.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !challenge.isEmpty else { throw AppAttestClientError.invalidResponse }
        return challenge
    }

    private func verifyAttestation(keyId: String, attestation: Data, challenge: String) async throws {
        let payload = VerifyRequest(
            keyId: keyId,
            attestation: attestation.base64EncodedString(),
            challenge: challenge
        )
        let body = try JSONEncoder().encode(payload)
        let (data, http) = try await post(path: "v1/attest/verify", body: body)
        guard http.statusCode == 200 else {
            throw AppAttestClientError.httpStatus(http.statusCode, Self.errorText(from: data))
        }
    }

    private func requestSession(keyId: String, assertion: Data, challenge: String) async throws -> SessionResponse {
        let payload = SessionRequest(
            keyId: keyId,
            assertion: assertion.base64EncodedString(),
            challenge: challenge
        )
        let body = try JSONEncoder().encode(payload)
        let (data, http) = try await post(path: "v1/attest/session", body: body)
        if http.statusCode != 200 {
            let message = Self.errorText(from: data)
            if Self.isUnknownKeyFailure(statusCode: http.statusCode, message: message) {
                throw AppAttestClientError.unknownKey
            }
            throw AppAttestClientError.httpStatus(http.statusCode, message)
        }
        let decoded = try JSONDecoder().decode(SessionResponse.self, from: data)
        let token = decoded.token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw AppAttestClientError.invalidResponse }
        return SessionResponse(token: token, expiresIn: decoded.expiresIn, tokenType: decoded.tokenType, install: decoded.install)
    }

    private func post(path: String, body: Data) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: try attestURL(path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 20
        if let secret = secretProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty {
            request.setValue(secret, forHTTPHeaderField: FitLogProxyConfig.proxySecretHeaderName)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AppAttestClientError.invalidResponse
        }
        return (data, http)
    }

    static func errorText(from data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = obj["error"] as? String {
                return error
            }
            if let error = obj["error"] as? [String: Any] {
                if let message = error["message"] as? String, !message.isEmpty {
                    return message
                }
                if let code = error["code"] as? String, !code.isEmpty {
                    return code
                }
            }
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func isUnknownKeyFailure(statusCode: Int, message: String) -> Bool {
        let lowered = message.lowercased()
        if lowered.contains("unknown key") { return true }
        if lowered.contains("unverified") { return true }
        return statusCode == 400 && lowered.contains("keyid")
    }

    /// Only a rejected App Attest key should wipe Keychain and re-attest.
    /// Transient DeviceCheck / network failures keep the existing key.
    static func isInvalidAppAttestKey(_ error: Error) -> Bool {
        #if canImport(DeviceCheck)
        if let dcError = error as? DCError, dcError.code == .invalidKey {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == DCError.errorDomain,
           nsError.code == DCError.Code.invalidKey.rawValue {
            return true
        }
        #endif
        return false
    }
}

// MARK: - Wire types

private struct ChallengeRequest: Encodable {
    let purpose: String
}

private struct ChallengeResponse: Decodable {
    let challenge: String
    let expiresIn: Int?
}

private struct VerifyRequest: Encodable {
    let keyId: String
    let attestation: String
    let challenge: String
}

private struct SessionRequest: Encodable {
    let keyId: String
    let assertion: String
    let challenge: String
}

private struct SessionResponse: Decodable {
    let token: String
    let expiresIn: Int?
    let tokenType: String?
    let install: String?
}
