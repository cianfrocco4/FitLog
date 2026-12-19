//
//  FitLogProxyConfig.swift
//  FitLog
//
//  Shared secret for authenticated backend proxy requests.
//

import Foundation
import os

enum FitLogProxyConfig {
    static let proxySecretHeaderName = "X-FitLog-Proxy-Secret"
    static let muscleWikiAPIKeyHeaderName = "X-API-Key"
    static let aiKindHeaderName = "X-FitLog-AI-Kind"
    static let clientVersionHeaderName = "X-FitLog-Client-Version"
    static let rcUserHeaderName = "X-FitLog-RC-User"

    /// Server-accepted `X-FitLog-AI-Kind` values. Unknown kinds are treated as `other`.
    enum AIKind: String, Sendable {
        case coachChat
        case programGeneration
        case other
    }

    private static let rcUserLock = OSAllocatedUnfairLock(initialState: String?.none)

    private static func trimmed(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// Optional shared secret sent as `X-FitLog-Proxy-Secret` when using the backend proxy.
    static var sharedSecret: String? {
        if let env = ProcessInfo.processInfo.environment["FITLOG_PROXY_SHARED_SECRET"].flatMap(trimmed) {
            return env
        }
        return (Bundle.main.object(forInfoDictionaryKey: "FITLOG_PROXY_SHARED_SECRET") as? String).flatMap(trimmed)
    }

    /// Snapshot of RevenueCat `appUserID` for `X-FitLog-RC-User`. Updated by `EntitlementStore`.
    static var revenueCatUserID: String? {
        rcUserLock.withLock { $0 }
    }

    static func setRevenueCatUserID(_ userID: String?) {
        let trimmedID = userID.flatMap(trimmed)
        rcUserLock.withLock { $0 = trimmedID }
    }

    /// Bundle short version and build, e.g. `1.1 (1)`.
    static var clientVersionHeaderValue: String {
        clientVersionHeaderValue(
            shortVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    static func clientVersionHeaderValue(shortVersion: String?, build: String?) -> String {
        let short = shortVersion.flatMap(trimmed)
        let buildValue = build.flatMap(trimmed)
        switch (short, buildValue) {
        case let (version?, build?):
            return "\(version) (\(build))"
        case let (version?, nil):
            return version
        case let (nil, build?):
            return build
        case (nil, nil):
            return "unknown"
        }
    }

    static func applyProxyAuthHeaders(to request: inout URLRequest) {
        guard let secret = sharedSecret else { return }
        request.setValue(secret, forHTTPHeaderField: proxySecretHeaderName)
    }

    /// Chat-completions proxy headers: shared secret, telemetry, and optional App Attest session.
    static func applyAIProxyHeaders(
        to request: inout URLRequest,
        kind: AIKind,
        authorizationHeaders: [String: String] = [:],
        clientVersion: String? = nil,
        rcUserID: String? = nil
    ) {
        applyProxyAuthHeaders(to: &request)
        request.setValue(kind.rawValue, forHTTPHeaderField: aiKindHeaderName)
        let version = (clientVersion ?? clientVersionHeaderValue).trimmingCharacters(in: .whitespacesAndNewlines)
        if !version.isEmpty {
            request.setValue(version, forHTTPHeaderField: clientVersionHeaderName)
        }
        let rcUser = (rcUserID ?? revenueCatUserID)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !rcUser.isEmpty {
            request.setValue(rcUser, forHTTPHeaderField: rcUserHeaderName)
        }
        if let authorization = authorizationHeaders["Authorization"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !authorization.isEmpty {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }
    }

    /// Headers AVPlayer must send when fetching branded form-guide MP4s.
    /// Proxy mode needs the shared secret; direct MuscleWiki access needs the API key.
    static func videoStreamHeaders(
        usesProxy: Bool,
        proxySharedSecret: String?,
        muscleWikiAPIKey: String?
    ) -> [String: String] {
        if usesProxy {
            guard let secret = proxySharedSecret?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !secret.isEmpty else { return [:] }
            return [proxySecretHeaderName: secret]
        }
        guard let key = muscleWikiAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { return [:] }
        return [muscleWikiAPIKeyHeaderName: key]
    }
}
