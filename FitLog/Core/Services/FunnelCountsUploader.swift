//
//  FunnelCountsUploader.swift
//  FitLog
//
//  Uploads completed UTC-day paywall totals to the proxy. Offline-safe,
//  never blocks UI, and sends no identifiers.
//

import Foundation
import os

protocol FunnelCountsTransport: Sendable {
    func post(_ payload: FunnelCountsUploadPayload) async throws
}

enum FunnelCountsUploadError: Error, Equatable {
    case missingProxy
    case rejected(Int)
    case transport
}

struct URLSessionFunnelCountsTransport: FunnelCountsTransport {
    var baseURL: String?
    var session: URLSession
    var secret: String?

    init(
        baseURL: String? = OpenAIConfig.aiBaseURL,
        session: URLSession = .shared,
        secret: String? = FitLogProxyConfig.sharedSecret
    ) {
        self.baseURL = baseURL
        self.session = session
        self.secret = secret
    }

    func post(_ payload: FunnelCountsUploadPayload) async throws {
        guard let baseURL, let url = URL(string: baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/v1/funnel-counts") else {
            throw FunnelCountsUploadError.missingProxy
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try payload.jsonData()
        request.timeoutInterval = 15
        if let secret, !secret.isEmpty {
            request.setValue(secret, forHTTPHeaderField: FitLogProxyConfig.proxySecretHeaderName)
        }
        let (_, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw FunnelCountsUploadError.rejected(status)
        }
    }
}

@MainActor
final class FunnelCountsUploader {
    static let shared = FunnelCountsUploader()

    private let store: FunnelDailyCountStore
    private let transport: any FunnelCountsTransport
    private let now: @MainActor () -> Date
    private let appVersion: @MainActor () -> String
    private let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
        category: "FunnelCounts"
    )
    private var inFlight = false

    init(
        store: FunnelDailyCountStore? = nil,
        transport: (any FunnelCountsTransport)? = nil,
        now: (@MainActor () -> Date)? = nil,
        appVersion: (@MainActor () -> String)? = nil
    ) {
        self.store = store ?? FunnelDailyCountStore()
        self.transport = transport ?? URLSessionFunnelCountsTransport()
        self.now = now ?? { Date() }
        self.appVersion = appVersion ?? { FunnelCountsAppVersion.current() }
    }

    /// Fire-and-forget. Safe to call from launch or foreground.
    func scheduleUploadIfNeeded() {
        Task { await uploadIfNeeded() }
    }

    @discardableResult
    func uploadIfNeeded() async -> Bool {
        guard !inFlight else { return false }
        let current = now()
        if store.hasSucceededToday(now: current) { return false }
        if store.isBackoffActive(now: current) { return false }

        let payloads = store.completedPayloads(now: current, fallbackAppVersion: appVersion())
        guard !payloads.isEmpty else { return false }

        inFlight = true
        defer { inFlight = false }

        var uploadedAny = false
        for payload in payloads {
            do {
                try await transport.post(payload)
                store.remove(day: payload.day)
                uploadedAny = true
            } catch {
                store.markUploadFailed(now: current)
                log.info("funnel_counts_upload_failed")
                return false
            }
        }
        if uploadedAny {
            store.markUploadSucceeded(today: FunnelDailyAggregator.utcDayString(for: current))
        }
        return uploadedAny
    }
}
