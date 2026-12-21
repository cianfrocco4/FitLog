//
//  CompetitorCSVDateParser.swift
//  FitLog
//
//  Multi-format date parsing for Fitbod, JEFIT, and Boostcamp exports.
//

import Foundation

enum CompetitorCSVDateParser {
    /// Parses ISO-8601, Fitbod `yyyy-MM-dd HH:mm:ss Z`, JEFIT unix seconds,
    /// `yyyy-MM-dd`, US/EU slash dates, and the formats Strong/Hevy already use.
    static func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let unix = unixSeconds(trimmed) {
            return unix
        }

        if let existing = DataTransferService.parseDate(trimmed) {
            return existing
        }

        let formats = [
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ssZ",
            "yyyy-MM-dd HH:mm:ss xx",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd",
            "MM/dd/yyyy HH:mm:ss",
            "MM/dd/yyyy HH:mm",
            "MM/dd/yyyy",
            "M/d/yyyy",
            "dd/MM/yyyy HH:mm:ss",
            "dd/MM/yyyy",
            "MM/dd/yy",
            "dd/MM/yy",
            "MMM d, yyyy",
            "MMMM d, yyyy",
            "d MMM yyyy",
            "dd MMM yyyy",
        ]
        let locales = [
            Locale(identifier: "en_US_POSIX"),
            Locale(identifier: "en_US"),
            Locale(identifier: "en_GB"),
            Locale.current,
        ]
        for locale in locales {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.isLenient = false
            for format in formats {
                formatter.dateFormat = format
                if let date = formatter.date(from: trimmed) {
                    return date
                }
            }
        }
        return nil
    }

    /// JEFIT `starttime` / `starttimie` values are unix seconds, sometimes empty.
    static func unixSeconds(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("-") || trimmed.contains("/") || trimmed.contains(":") {
            return nil
        }
        guard let value = Double(trimmed), value.isFinite, value > 0 else { return nil }
        // Milliseconds occasionally appear in web exports.
        if value > 10_000_000_000 {
            return Date(timeIntervalSince1970: value / 1000)
        }
        if value > 1_000_000_000 {
            return Date(timeIntervalSince1970: value)
        }
        return nil
    }
}
