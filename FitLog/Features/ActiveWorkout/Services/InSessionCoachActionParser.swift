//
//  InSessionCoachActionParser.swift
//  FitLog
//
//  Extracts a mid-workout action block from Coach replies and returns
//  readable prose when the block is missing or malformed.
//

import Foundation

enum InSessionCoachActionParser {
    static func parse(_ raw: String) -> InSessionCoachParseResult {
        let stripped = stripActionArtifacts(from: raw)
        let fallbackText = stripped.isEmpty ? readableFallback(from: raw) : stripped

        guard let data = extractJSONData(from: raw) else {
            return InSessionCoachParseResult(displayText: fallbackText, payload: nil)
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            return InSessionCoachParseResult(displayText: fallbackText, payload: nil)
        }

        guard let root = object as? [String: Any] else {
            return InSessionCoachParseResult(displayText: fallbackText, payload: nil)
        }

        let reply = stringValue(root["reply"])?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayText = reply.isEmpty ? fallbackText : reply

        if let payload = decodePayload(from: root) {
            return InSessionCoachParseResult(displayText: displayText, payload: payload)
        }
        return InSessionCoachParseResult(displayText: displayText, payload: nil)
    }

    static func stripActionArtifacts(from raw: String) -> String {
        var text = raw
        if let start = text.range(of: "```json") {
            if let end = text.range(of: "```", range: start.upperBound..<text.endIndex) {
                text.removeSubrange(start.lowerBound..<end.upperBound)
            } else {
                text.removeSubrange(start.lowerBound..<text.endIndex)
            }
        } else if let start = text.range(of: "```") {
            if let end = text.range(of: "```", range: start.upperBound..<text.endIndex) {
                let slice = String(text[start.upperBound..<end.lowerBound])
                if slice.contains("{") {
                    text.removeSubrange(start.lowerBound..<end.upperBound)
                }
            } else if text[start.upperBound...].contains("{") {
                text.removeSubrange(start.lowerBound..<text.endIndex)
            }
        }

        if let start = text.range(of: "<inSessionAction", options: .caseInsensitive) {
            if let end = text.range(of: "</inSessionAction>", options: .caseInsensitive, range: start.lowerBound..<text.endIndex) {
                text.removeSubrange(start.lowerBound..<end.upperBound)
            } else {
                text.removeSubrange(start.lowerBound..<text.endIndex)
            }
        }

        if let start = text.firstIndex(of: "{"),
           let end = text.lastIndex(of: "}"),
           end > start {
            let slice = String(text[start...end])
            if slice.contains("inSessionAction")
                || slice.contains("\"reply\"")
                || slice.contains("swap_exercise")
                || slice.contains("adjust_target")
                || slice.contains("add_warmup") {
                text.removeSubrange(start...end)
            }
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func readableFallback(from raw: String) -> String {
        let stripped = stripActionArtifacts(from: raw)
        if !stripped.isEmpty { return stripped }
        return raw
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJSONData(from raw: String) -> Data? {
        if let startRange = raw.range(of: "```json"),
           let endRange = raw.range(of: "```", range: startRange.upperBound..<raw.endIndex) {
            let slice = String(raw[startRange.upperBound..<endRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if slice.hasPrefix("{"), let data = slice.data(using: .utf8) {
                return data
            }
        }

        if let tagged = extractTaggedJSON(from: raw) {
            return tagged
        }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) {
            return data
        }
        guard let start = trimmed.firstIndex(of: "{"),
              let end = trimmed.lastIndex(of: "}"),
              end > start
        else { return nil }
        return String(trimmed[start...end]).data(using: .utf8)
    }

    private static func extractTaggedJSON(from raw: String) -> Data? {
        guard let start = raw.range(of: "<inSessionAction", options: .caseInsensitive),
              let openEnd = raw.range(of: ">", range: start.upperBound..<raw.endIndex),
              let close = raw.range(of: "</inSessionAction>", options: .caseInsensitive, range: openEnd.upperBound..<raw.endIndex)
        else { return nil }
        let slice = String(raw[openEnd.upperBound..<close.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return slice.data(using: .utf8)
    }

    private static func decodePayload(from root: [String: Any]) -> InSessionCoachActionPayload? {
        if let nested = dictionaryValue(root["inSessionAction"]) ?? dictionaryValue(root["action"]) {
            return decodeActionDictionary(nested)
        }
        if let actions = root["actions"] as? [Any] {
            for item in actions {
                if let dictionary = item as? [String: Any],
                   let payload = decodeV13Action(dictionary) {
                    return payload
                }
            }
        }
        if root["type"] != nil || root["kind"] != nil {
            return decodeActionDictionary(root)
        }
        return nil
    }

    private static func decodeV13Action(_ dictionary: [String: Any]) -> InSessionCoachActionPayload? {
        let kindRaw = stringValue(dictionary["kind"]) ?? stringValue(dictionary["type"]) ?? ""
        guard let kind = InSessionCoachActionKind.parse(kindRaw) else { return nil }
        var merged = dictionary
        if let payload = dictionary["payload"] as? [String: Any] {
            for (key, value) in payload {
                merged[key] = value
            }
        }
        merged["kind"] = kind.rawValue
        return decodeActionDictionary(merged)
    }

    private static func decodeActionDictionary(_ dictionary: [String: Any]) -> InSessionCoachActionPayload? {
        let kindRaw = stringValue(dictionary["type"])
            ?? stringValue(dictionary["kind"])
            ?? ""
        guard let kind = InSessionCoachActionKind.parse(kindRaw) else { return nil }

        let exerciseId = uuidValue(dictionary["exerciseId"])
            ?? uuidValue(dictionary["toExerciseId"])
            ?? uuidValue(dictionary["exercise_id"])
        let exerciseName = stringValue(dictionary["exerciseName"])
            ?? stringValue(dictionary["toExerciseName"])
            ?? stringValue(dictionary["name"])
            ?? stringValue(dictionary["exercise"])

        let storedPounds = doubleValue(dictionary["targetWeightLb"])
        let displayWeight = doubleValue(dictionary["targetWeight"])
            ?? doubleValue(dictionary["weight"])
        let targetWeight = storedPounds ?? displayWeight
        let targetReps = intValue(dictionary["targetReps"])
            ?? intValue(dictionary["reps"])
        let unit = stringValue(dictionary["unit"])
        let warmupCount = intValue(dictionary["warmupCount"])
            ?? intValue(dictionary["count"])
            ?? intValue(dictionary["warmUpCount"])

        var warmupSets: [InSessionCoachWarmupSet] = []
        let rawWarmupSets = (dictionary["warmupSets"] as? [Any]) ?? (dictionary["sets"] as? [Any])
        // Only a non-empty list is an explicit prescription. Null, a non-array,
        // or [] still allows a count-based ramp.
        let warmupSetsExplicit = !(rawWarmupSets ?? []).isEmpty
        if let rawSets = rawWarmupSets {
            for item in rawSets {
                guard let set = item as? [String: Any] else { continue }
                guard let weight = doubleValue(set["weight"]) ?? doubleValue(set["weightLb"]) ?? doubleValue(set["targetWeight"]),
                      let reps = intValue(set["reps"]) ?? intValue(set["targetReps"])
                else { continue }
                warmupSets.append(
                    InSessionCoachWarmupSet(
                        weight: weight,
                        reps: reps,
                        unit: stringValue(set["unit"]) ?? unit
                    )
                )
            }
        }

        return InSessionCoachActionPayload(
            kind: kind,
            exerciseId: exerciseId,
            exerciseName: exerciseName,
            targetWeight: targetWeight,
            targetReps: targetReps,
            unit: unit,
            warmupCount: warmupCount,
            warmupSets: warmupSets,
            warmupSetsExplicit: warmupSetsExplicit,
            weightIsStoredPounds: storedPounds != nil
        )
    }

    private static func dictionaryValue(_ raw: Any?) -> [String: Any]? {
        raw as? [String: Any]
    }

    private static func stringValue(_ raw: Any?) -> String? {
        switch raw {
        case let value as String:
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case let value as NSNumber:
            return value.stringValue
        default:
            return nil
        }
    }

    private static func uuidValue(_ raw: Any?) -> UUID? {
        guard let string = stringValue(raw) else { return nil }
        return UUID(uuidString: string)
    }

    private static func intValue(_ raw: Any?) -> Int? {
        switch raw {
        case let value as Int:
            return value
        case let value as NSNumber:
            let double = value.doubleValue
            guard double.isFinite, double.rounded() == double else { return nil }
            return value.intValue
        case let value as String:
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        switch raw {
        case let value as Double:
            return value
        case let value as Int:
            return Double(value)
        case let value as NSNumber:
            return value.doubleValue
        case let value as String:
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }
}
