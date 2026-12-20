//
//  LimitationNoteSanitizer.swift
//  FitLog
//
//  Strips prompt-injection and control characters from user limitation notes.
//

import Foundation

enum LimitationNoteSanitizer {
    static let maxGraphemes = 120

    static func clean(_ raw: String?) -> String? {
        guard var text = raw else { return nil }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        var scalars: [Unicode.Scalar] = []
        scalars.reserveCapacity(text.unicodeScalars.count)
        for scalar in text.unicodeScalars {
            if shouldReplaceWithSpace(scalar) {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        text = String(String.UnicodeScalarView(scalars))
        text = text.replacingOccurrences(of: "`", with: "")
        text = text.replacingOccurrences(of: "\"\"\"", with: "")
        text = text.replacingOccurrences(of: "<<<", with: "")
        text = text.replacingOccurrences(of: ">>>", with: "")
        text = collapseWhitespace(text)
        guard !text.isEmpty else { return nil }
        if text.count > maxGraphemes {
            text = String(text.prefix(maxGraphemes))
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.isEmpty ? nil : text
    }

    private static func shouldReplaceWithSpace(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "\n" || scalar == "\r" || scalar == "\t" {
            return true
        }
        switch scalar.properties.generalCategory {
        case .control, .format:
            return true
        default:
            break
        }
        switch scalar.value {
        case 0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069:
            return true
        default:
            return false
        }
    }

    private static func collapseWhitespace(_ text: String) -> String {
        let parts = text.split { $0.isWhitespace || $0.isNewline }
        return parts.joined(separator: " ")
    }
}
