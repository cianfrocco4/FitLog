//
//  CompetitorCSVValueParser.swift
//  FitLog
//
//  Shared weight, reps, RPE/RIR, warmup, and unit parsing for competitor CSVs.
//

import Foundation

enum CompetitorCSVValueParser {
    static func parseWeightUnit(_ raw: String) -> WeightDisplayUnit? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "kg", "kgs", "kilogram", "kilograms":
            return .kilograms
        case "lb", "lbs", "pound", "pounds":
            return .pounds
        default:
            return nil
        }
    }

    /// Blank, `bw`, and `bodyweight` are stored as 0 lb. Non-numeric text returns nil.
    static func storedPounds(from cell: String, unit: WeightDisplayUnit) -> Double? {
        if cell.isEmpty { return 0 }
        guard let amount = parseStrictWeight(cell) else { return nil }
        switch unit {
        case .pounds:
            return amount
        case .kilograms:
            return amount * WeightStoreConversion.poundsPerKilogram
        }
    }

    static func parseStrictWeight(_ raw: String) -> Double? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let lower = text.lowercased()
        if lower == "bw" || lower == "bodyweight" || lower == "body weight" { return 0 }
        for suffix in ["lbs", "lb", "kgs", "kg"] where lower.hasSuffix(suffix) {
            text = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }

    static func parseReps(_ raw: String, allowZero: Bool = false) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return allowZero ? 0 : nil }
        if let whole = Int(text), whole > 0 || (allowZero && whole == 0) { return whole }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value == value.rounded() else { return nil }
        if value > 0 || (allowZero && value == 0) {
            guard value <= Double(Int.max) else { return nil }
            return Int(value)
        }
        return nil
    }

    /// RPE is kept only inside 1...10.
    static func parseRPE(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, (1.0...10.0).contains(value) else { return nil }
        return value
    }

    /// Boostcamp RIR (reps in reserve) maps onto RPE as `10 - RIR`, clamped to 1...10.
    static func rpeFromRIR(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let rir = Double(normalized), rir.isFinite, rir >= 0, rir <= 10 else { return nil }
        let rpe = 10 - rir
        guard (1.0...10.0).contains(rpe) else { return rpe == 0 ? 1 : nil }
        return rpe
    }

    static func parseBoolFlag(_ raw: String) -> Bool {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "warmup", "warm-up", "warm up":
            return true
        default:
            return false
        }
    }

    static func parseOptionalDouble(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    static func parseOptionalInt(_ raw: String) -> Int? {
        guard let value = parseOptionalDouble(raw), value == value.rounded() else { return nil }
        guard value >= Double(Int.min), value <= Double(Int.max) else { return nil }
        return Int(value)
    }
}
