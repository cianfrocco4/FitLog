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
    static func parse(_ raw: String, locale: Locale = .current) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let unix = unixSeconds(trimmed) {
            return unix
        }

        if let existing = DataTransferService.parseDate(trimmed) {
            return existing
        }

        if let slash = parseSlashDate(trimmed, locale: locale) {
            return slash
        }

        let formats = [
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ssZ",
            "yyyy-MM-dd HH:mm:ss xx",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd",
            "MMM d, yyyy",
            "MMMM d, yyyy",
            "d MMM yyyy",
            "dd MMM yyyy",
        ]
        let locales = [
            Locale(identifier: "en_US_POSIX"),
            locale,
            Locale(identifier: "en_US"),
            Locale(identifier: "en_GB"),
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

    /// Slash dates use day/month only when the first number cannot be a month,
    /// month/day when the second cannot be a month, otherwise the locale order.
    static func parseSlashDate(_ raw: String, locale: Locale = .current) -> Date? {
        let pattern = #"^(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = regex.firstMatch(in: raw, range: range), match.numberOfRanges >= 4 else { return nil }

        func intValue(_ index: Int) -> Int? {
            guard match.range(at: index).location != NSNotFound,
                  let swiftRange = Range(match.range(at: index), in: raw)
            else { return nil }
            return Int(raw[swiftRange])
        }

        guard let first = intValue(1), let second = intValue(2), var year = intValue(3) else { return nil }
        if year < 100 { year += 2000 }
        let hour = intValue(4) ?? 0
        let minute = intValue(5) ?? 0
        let secondValue = intValue(6) ?? 0

        let monthFirst: Bool
        if first > 12, second <= 12 {
            monthFirst = false
        } else if second > 12, first <= 12 {
            monthFirst = true
        } else if first <= 12, second <= 12 {
            monthFirst = localePrefersMonthFirst(locale)
        } else {
            return nil
        }

        let month = monthFirst ? first : second
        let day = monthFirst ? second : first
        guard (1...12).contains(month), (0...23).contains(hour), (0...59).contains(minute), (0...59).contains(secondValue) else {
            return nil
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = secondValue
        guard let date = Calendar.current.date(from: components) else { return nil }
        let resolved = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard resolved.year == year,
              resolved.month == month,
              resolved.day == day,
              resolved.hour == hour,
              resolved.minute == minute,
              resolved.second == secondValue
        else { return nil }
        return date
    }

    static func localePrefersMonthFirst(_ locale: Locale) -> Bool {
        let template = DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: locale) ?? "M/d"
        return template.first == "M"
    }

    /// True when the source value has a calendar day and no clock time.
    static func isDateOnly(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        if trimmed.contains(":") { return false }
        if unixSeconds(trimmed) != nil { return false }
        return parse(trimmed) != nil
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
