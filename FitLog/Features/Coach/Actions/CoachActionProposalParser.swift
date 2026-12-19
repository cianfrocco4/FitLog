//
//  CoachActionProposalParser.swift
//  FitLog
//
//  Safe, element-by-element decoder for Coach structured replies.
//  Matches `AIService.parseStructuredCoachResponse` JSON extraction.
//

import Foundation

enum CoachActionProposalParser {
    static func parse(_ raw: String) -> CoachActionParseResult {
        let fallbackReply = stripJSONArtifacts(from: raw)

        if isTruncatedJSONFence(raw) {
            return CoachActionParseResult(
                reply: fallbackReply,
                schemaVersion: nil,
                proposals: [],
                rejections: [
                    CoachActionRejection(
                        reason: .truncatedJSON,
                        message: "Coach JSON fence was truncated before a closing ```."
                    )
                ]
            )
        }

        guard let data = extractJSONData(from: raw) else {
            return CoachActionParseResult(
                reply: fallbackReply,
                schemaVersion: nil,
                proposals: [],
                rejections: raw.contains("{")
                    ? [CoachActionRejection(reason: .malformedJSON, message: "Could not extract a JSON object from the assistant reply.")]
                    : []
            )
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            return CoachActionParseResult(
                reply: fallbackReply,
                schemaVersion: nil,
                proposals: [],
                rejections: [
                    CoachActionRejection(
                        reason: looksTruncated(data) ? .truncatedJSON : .malformedJSON,
                        message: "Coach JSON could not be parsed."
                    )
                ]
            )
        }

        guard let root = object as? [String: Any] else {
            return CoachActionParseResult(
                reply: fallbackReply,
                schemaVersion: nil,
                proposals: [],
                rejections: [
                    CoachActionRejection(reason: .malformedJSON, message: "Coach JSON root must be an object.")
                ]
            )
        }

        let decodedReply = CoachActionDecoding.stringValue(root["reply"])?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let reply = decodedReply.isEmpty ? fallbackReply : decodedReply

        let schemaVersion = CoachActionDecoding.intValue(root["schemaVersion"]) ?? CoachActionSchemaVersion.current
        if schemaVersion > CoachActionSchemaVersion.current {
            return CoachActionParseResult(
                reply: reply,
                schemaVersion: schemaVersion,
                proposals: [],
                rejections: [
                    CoachActionRejection(
                        reason: .unsupportedSchemaVersion,
                        message: "schemaVersion \(schemaVersion) is newer than supported version \(CoachActionSchemaVersion.current)."
                    )
                ]
            )
        }

        guard let rawActions = root["actions"] else {
            return CoachActionParseResult(
                reply: reply,
                schemaVersion: schemaVersion,
                proposals: [],
                rejections: []
            )
        }

        guard let actionItems = rawActions as? [Any] else {
            return CoachActionParseResult(
                reply: reply,
                schemaVersion: schemaVersion,
                proposals: [],
                rejections: [
                    CoachActionRejection(reason: .malformedJSON, message: "actions must be an array.")
                ]
            )
        }

        var proposals: [CoachActionProposal] = []
        var rejections: [CoachActionRejection] = []

        for (index, item) in actionItems.enumerated() {
            switch decodeAction(item, index: index, schemaVersion: schemaVersion) {
            case .success(let proposal):
                proposals.append(proposal)
            case .failure(let rejection):
                rejections.append(rejection)
            }
        }

        return CoachActionParseResult(
            reply: reply,
            schemaVersion: schemaVersion,
            proposals: proposals,
            rejections: rejections
        )
    }

    // MARK: - Extraction (AIService conventions)

    static func extractJSONData(from raw: String) -> Data? {
        if let startRange = raw.range(of: "```json"),
           let endRange = raw.range(of: "```", range: startRange.upperBound..<raw.endIndex) {
            let slice = String(raw[startRange.upperBound..<endRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if slice.hasPrefix("{"), let data = slice.data(using: .utf8) {
                return data
            }
        }
        return extractBareJSONData(from: raw)
    }

    private static func extractBareJSONData(from raw: String) -> Data? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) {
            return data
        }
        guard let start = trimmed.firstIndex(of: "{"),
              let end = trimmed.lastIndex(of: "}") else { return nil }
        return String(trimmed[start...end]).data(using: .utf8)
    }

    private static func isTruncatedJSONFence(_ raw: String) -> Bool {
        guard let start = raw.range(of: "```json") else { return false }
        return raw.range(of: "```", range: start.upperBound..<raw.endIndex) == nil
    }

    private static func looksTruncated(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("{") && !trimmed.hasSuffix("}")
    }

    static func stripJSONArtifacts(from raw: String) -> String {
        var text = raw
        if let start = text.range(of: "```json") {
            if let end = text.range(of: "```", range: start.upperBound..<text.endIndex) {
                text.removeSubrange(start.lowerBound..<end.upperBound)
            } else {
                text.removeSubrange(start.lowerBound..<text.endIndex)
            }
        } else if let start = text.firstIndex(of: "{"),
                  let end = text.lastIndex(of: "}"),
                  end > start,
                  text[start...].contains("\"reply\"") {
            text.removeSubrange(start...end)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Per-action decode

    private enum ActionDecode {
        case success(CoachActionProposal)
        case failure(CoachActionRejection)
    }

    private static func decodeAction(_ item: Any, index: Int, schemaVersion: Int) -> ActionDecode {
        guard let dictionary = item as? [String: Any] else {
            return .failure(
                CoachActionRejection(
                    index: index,
                    reason: .malformedJSON,
                    message: "Action at index \(index) is not an object."
                )
            )
        }

        let kind = CoachActionDecoding.stringValue(dictionary["kind"])?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !kind.isEmpty else {
            return .failure(
                CoachActionRejection(
                    index: index,
                    reason: .missingRequiredField,
                    message: "Action is missing kind."
                )
            )
        }

        let title = CoachActionDecoding.stringValue(dictionary["title"])?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else {
            return .failure(
                CoachActionRejection(
                    index: index,
                    kind: kind,
                    reason: .missingRequiredField,
                    message: "Action is missing a title."
                )
            )
        }

        let detail = CoachActionDecoding.stringValue(dictionary["detail"])?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prefill = CoachActionDecoding.stringValue(dictionary["prefill"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let id = CoachActionDecoding.uuidValue(dictionary["id"]) ?? UUID()
        let payloadSource = payloadDictionary(from: dictionary)

        let payload: CoachActionPayload
        switch kind {
        case CoachActionKindV13.swapExercise.rawValue:
            switch decodeSwap(payloadSource, index: index, kind: kind) {
            case .success(let swap): payload = .swapExercise(swap)
            case .failure(let rejection): return .failure(rejection)
            }
        case CoachActionKindV13.editMesocycleDay.rawValue:
            switch decodeMesocycle(payloadSource, index: index, kind: kind) {
            case .success(let edit): payload = .editMesocycleDay(edit)
            case .failure(let rejection): return .failure(rejection)
            }
        case CoachActionKindV13.applySessionAdjustment.rawValue:
            switch decodeAdjustment(payloadSource, index: index, kind: kind) {
            case .success(let adjustment): payload = .applySessionAdjustment(adjustment)
            case .failure(let rejection): return .failure(rejection)
            }
        default:
            if let navigation = CoachChatActionKind(rawValue: kind) {
                payload = .navigation(navigation)
            } else {
                return .failure(
                    CoachActionRejection(
                        index: index,
                        kind: kind,
                        reason: .unknownKind,
                        message: "Unknown action kind \(kind)."
                    )
                )
            }
        }

        return .success(
            CoachActionProposal(
                id: id,
                schemaVersion: schemaVersion,
                title: title,
                detail: detail,
                payload: payload,
                applyToTemplate: payload.applyToTemplate,
                prefill: (prefill?.isEmpty == false) ? prefill : nil
            )
        )
    }

    private static func payloadDictionary(from action: [String: Any]) -> [String: Any] {
        var merged = action
        if let nested = action["payload"] as? [String: Any] {
            for (key, value) in nested {
                merged[key] = value
            }
        }
        return merged
    }

    private enum PayloadDecode<T> {
        case success(T)
        case failure(CoachActionRejection)
    }

    private static func decodeSwap(
        _ dictionary: [String: Any],
        index: Int,
        kind: String
    ) -> PayloadDecode<SwapExercisePayload> {
        guard let scopeRaw = CoachActionDecoding.stringValue(dictionary["targetScope"])?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let scope = CoachActionSwapTargetScope(rawValue: scopeRaw)
        else {
            return .failure(missing(index: index, kind: kind, field: "targetScope"))
        }
        guard let fromExerciseId = CoachActionDecoding.uuidValue(dictionary["fromExerciseId"]) else {
            return .failure(missing(index: index, kind: kind, field: "fromExerciseId"))
        }
        guard let toExerciseId = CoachActionDecoding.uuidValue(dictionary["toExerciseId"]) else {
            return .failure(missing(index: index, kind: kind, field: "toExerciseId"))
        }

        let preserve = CoachActionDecoding.boolValue(dictionary["preservePrescription"]) ?? true
        let recommendedSets = CoachActionDecoding.isAbsentOrNull(dictionary["recommendedSets"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["recommendedSets"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["recommendedSets"]), recommendedSets == nil {
            return .failure(invalid(index: index, kind: kind, field: "recommendedSets"))
        }

        var recommendedReps = CoachActionDecoding.stringValue(dictionary["recommendedReps"])
        if let reps = recommendedReps {
            recommendedReps = reps.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let programDayKey = CoachActionDecoding.stringValue(dictionary["programDayKey"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return .success(
            SwapExercisePayload(
                targetScope: scope,
                fromExerciseId: fromExerciseId,
                toExerciseId: toExerciseId,
                preservePrescription: preserve,
                recommendedSets: recommendedSets,
                recommendedReps: recommendedReps,
                programDayKey: (programDayKey?.isEmpty == false) ? programDayKey : nil,
                applyToTemplate: CoachActionDecoding.applyToTemplate(from: dictionary)
            )
        )
    }

    private static func decodeMesocycle(
        _ dictionary: [String: Any],
        index: Int,
        kind: String
    ) -> PayloadDecode<EditMesocycleDayPayload> {
        guard let operationRaw = CoachActionDecoding.stringValue(dictionary["operation"])?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let operation = CoachMesocycleDayOperation(rawValue: operationRaw)
        else {
            return .failure(missing(index: index, kind: kind, field: "operation"))
        }

        let dayKey = CoachActionDecoding.stringValue(dictionary["dayKey"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dayIndex = CoachActionDecoding.isAbsentOrNull(dictionary["dayIndex"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["dayIndex"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["dayIndex"]), dayIndex == nil {
            return .failure(invalid(index: index, kind: kind, field: "dayIndex"))
        }

        let newFocusLabel = CoachActionDecoding.stringValue(dictionary["newFocusLabel"])
        let swapWithDayIndex = CoachActionDecoding.isAbsentOrNull(dictionary["swapWithDayIndex"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["swapWithDayIndex"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["swapWithDayIndex"]), swapWithDayIndex == nil {
            return .failure(invalid(index: index, kind: kind, field: "swapWithDayIndex"))
        }

        var volumeMultiplier: Double?
        if !CoachActionDecoding.isAbsentOrNull(dictionary["volumeMultiplier"]) {
            guard let value = CoachActionDecoding.doubleValue(dictionary["volumeMultiplier"]) else {
                return .failure(invalid(index: index, kind: kind, field: "volumeMultiplier"))
            }
            volumeMultiplier = value
        }

        let setDelta = CoachActionDecoding.isAbsentOrNull(dictionary["setDelta"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["setDelta"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["setDelta"]), setDelta == nil {
            return .failure(invalid(index: index, kind: kind, field: "setDelta"))
        }

        return .success(
            EditMesocycleDayPayload(
                dayKey: (dayKey?.isEmpty == false) ? dayKey : nil,
                dayIndex: dayIndex,
                operation: operation,
                newFocusLabel: newFocusLabel,
                swapWithDayIndex: swapWithDayIndex,
                volumeMultiplier: volumeMultiplier,
                setDelta: setDelta,
                applyToTemplate: CoachActionDecoding.applyToTemplate(from: dictionary)
            )
        )
    }

    private static func decodeAdjustment(
        _ dictionary: [String: Any],
        index: Int,
        kind: String
    ) -> PayloadDecode<ApplySessionAdjustmentPayload> {
        guard let exerciseId = CoachActionDecoding.uuidValue(dictionary["exerciseId"]) else {
            return .failure(missing(index: index, kind: kind, field: "exerciseId"))
        }
        guard let reasonRaw = CoachActionDecoding.stringValue(dictionary["reason"]) else {
            return .failure(missing(index: index, kind: kind, field: "reason"))
        }

        var targetWeightLb: Double?
        if !CoachActionDecoding.isAbsentOrNull(dictionary["targetWeightLb"]) {
            guard let value = CoachActionDecoding.doubleValue(dictionary["targetWeightLb"]) else {
                return .failure(invalid(index: index, kind: kind, field: "targetWeightLb"))
            }
            targetWeightLb = value
        }

        let targetReps = CoachActionDecoding.isAbsentOrNull(dictionary["targetReps"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["targetReps"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["targetReps"]), targetReps == nil {
            return .failure(invalid(index: index, kind: kind, field: "targetReps"))
        }

        let targetSets = CoachActionDecoding.isAbsentOrNull(dictionary["targetSets"])
            ? nil
            : CoachActionDecoding.intValue(dictionary["targetSets"])
        if !CoachActionDecoding.isAbsentOrNull(dictionary["targetSets"]), targetSets == nil {
            return .failure(invalid(index: index, kind: kind, field: "targetSets"))
        }

        var targetRPE: Double?
        if !CoachActionDecoding.isAbsentOrNull(dictionary["targetRPE"]) {
            guard let value = CoachActionDecoding.doubleValue(dictionary["targetRPE"]) else {
                return .failure(invalid(index: index, kind: kind, field: "targetRPE"))
            }
            targetRPE = value
        }

        return .success(
            ApplySessionAdjustmentPayload(
                exerciseId: exerciseId,
                targetWeightLb: targetWeightLb,
                targetReps: targetReps,
                targetSets: targetSets,
                targetRPE: targetRPE,
                applyToTemplate: CoachActionDecoding.applyToTemplate(from: dictionary),
                reason: reasonRaw
            )
        )
    }

    private static func missing(index: Int, kind: String, field: String) -> CoachActionRejection {
        CoachActionRejection(
            index: index,
            kind: kind,
            reason: .missingRequiredField,
            message: "Missing required field \(field)."
        )
    }

    private static func invalid(index: Int, kind: String, field: String) -> CoachActionRejection {
        CoachActionRejection(
            index: index,
            kind: kind,
            reason: .invalidField,
            message: "Invalid value for \(field)."
        )
    }
}
