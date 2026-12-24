//
//  CoachPromptCopySanitizer.swift
//  FitLog
//
//  Keeps Coach prefill copy free of emails, notes, and medical framing.
//

import Foundation

enum CoachPromptCopySanitizer {
    static let maxLabelLength = 48
    static let maxPromptLength = 800

    /// Workout / exercise labels only. Emails and empty strings fall back.
    static func trainingLabel(_ raw: String?, fallback: String) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        if looksLikePersonalIdentifier(trimmed) { return fallback }
        if trimmed.count <= maxLabelLength { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maxLabelLength)
        return String(trimmed[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Limitation pill text without user notes. Empty when nothing usable remains.
    static func limitationSummary(_ raw: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        if let noteRange = text.range(of: " note:", options: .caseInsensitive) {
            text = String(text[..<noteRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if looksLikePersonalIdentifier(text) { return nil }
        return text.isEmpty ? nil : text
    }

    static func prompt(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxPromptLength else { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maxPromptLength)
        return String(trimmed[..<end])
    }

    static func looksLikePersonalIdentifier(_ text: String) -> Bool {
        if text.contains("@") { return true }
        let lowered = text.lowercased()
        if lowered.contains("email") { return true }
        return false
    }
}
