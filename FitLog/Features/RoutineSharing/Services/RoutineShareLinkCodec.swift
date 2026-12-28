//
//  RoutineShareLinkCodec.swift
//  FitLog
//
//  Compact carbide:// and fitlog:// share links. Decode is fail-closed.
//

import Compression
import Foundation

enum RoutineShareLinkCodec {
    static let carbideScheme = "carbide"
    static let fitlogScheme = "fitlog"
    static let importHost = "import"
    static let payloadQueryItem = "payload"
    static let maxEncodedPayloadLength = 24_000
    static let compressionThreshold = 1_500

    static func makeURL(for document: RoutineSharingDocument) throws -> URL {
        let payload = try encodePayload(for: document)
        var components = URLComponents()
        components.scheme = carbideScheme
        components.host = importHost
        components.queryItems = [URLQueryItem(name: payloadQueryItem, value: payload)]
        guard let url = components.url else { throw RoutineSharingError.corruptShareLink }
        return url
    }

    static func encodePayload(for document: RoutineSharingDocument) throws -> String {
        let json = try RoutineSharingCodec.encode(document)
        let compressed: Bool
        let body: Data
        if json.count > compressionThreshold, let packed = zlibCompress(json), packed.count < json.count {
            compressed = true
            body = packed
        } else {
            compressed = false
            body = json
        }
        let prefix = compressed ? "z." : "j."
        let payload = prefix + base64URLEncode(body)
        guard payload.count <= maxEncodedPayloadLength else {
            throw RoutineSharingError.oversizedShareLink
        }
        return payload
    }

    static func document(from url: URL) throws -> RoutineSharingDocument {
        guard isImportURL(url) else { throw RoutineSharingError.corruptShareLink }
        guard let payload = payload(from: url) else { throw RoutineSharingError.corruptShareLink }
        return try document(fromPayload: payload)
    }

    static func document(fromPastedText text: String) throws -> RoutineSharingDocument {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RoutineSharingError.corruptShareLink }
        if let url = URL(string: trimmed), isImportURL(url) {
            return try document(from: url)
        }
        return try document(fromPayload: trimmed)
    }

    static func document(fromPayload payload: String) throws -> RoutineSharingDocument {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RoutineSharingError.corruptShareLink }
        guard trimmed.count <= maxEncodedPayloadLength else { throw RoutineSharingError.oversizedShareLink }
        guard isAllowedPayload(trimmed) else { throw RoutineSharingError.corruptShareLink }

        let compressed: Bool
        let encoded: String
        if trimmed.hasPrefix("z.") {
            compressed = true
            encoded = String(trimmed.dropFirst(2))
        } else if trimmed.hasPrefix("j.") {
            compressed = false
            encoded = String(trimmed.dropFirst(2))
        } else {
            throw RoutineSharingError.corruptShareLink
        }
        guard !encoded.isEmpty, let body = base64URLDecode(encoded) else {
            throw RoutineSharingError.corruptShareLink
        }

        let json: Data
        if compressed {
            guard let unpacked = zlibDecompress(body, maxOutput: RoutineSharingCodec.maxJSONBytes) else {
                throw RoutineSharingError.corruptShareLink
            }
            json = unpacked
        } else {
            json = body
        }
        guard json.count <= RoutineSharingCodec.maxJSONBytes else {
            throw RoutineSharingError.oversizedShareLink
        }
        return try RoutineSharingCodec.decode(json)
    }

    static func isImportURL(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == carbideScheme || scheme == fitlogScheme else { return false }
        return url.host?.lowercased() == importHost
    }

    static func payload(from url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == payloadQueryItem })?
            .value
    }

    private static func isAllowedPayload(_ payload: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.")
        return payload.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64URLDecode(_ string: String) -> Data? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }

    private static func zlibCompress(_ data: Data) -> Data? {
        data.withUnsafeBytes { raw -> Data? in
            guard let src = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            let destCapacity = data.count + 64
            var dest = Data(count: destCapacity)
            let written = dest.withUnsafeMutableBytes { destRaw -> Int in
                guard let destPtr = destRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(destPtr, destCapacity, src, data.count, nil, COMPRESSION_ZLIB)
            }
            guard written > 0 else { return nil }
            dest.count = written
            return dest
        }
    }

    private static func zlibDecompress(_ data: Data, maxOutput: Int) -> Data? {
        data.withUnsafeBytes { raw -> Data? in
            guard let src = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            var dest = Data(count: maxOutput)
            let written = dest.withUnsafeMutableBytes { destRaw -> Int in
                guard let destPtr = destRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(destPtr, maxOutput, src, data.count, nil, COMPRESSION_ZLIB)
            }
            guard written > 0 else { return nil }
            dest.count = written
            return dest
        }
    }
}
