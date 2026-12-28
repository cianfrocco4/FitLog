//
//  InSessionCoachPromptBuilder.swift
//  FitLog
//
//  Mid-workout Coach context and the structured action-block contract.
//

import Foundation

enum InSessionCoachPromptBuilder {
    static func contextSnapshot(
        live: InSessionCoachLiveContext,
        catalogNames: [String]
    ) -> String {
        let unit = live.displayUnit.shortLabel
        let weightText: String
        if let weight = live.currentTargetWeightLb {
            let display = WeightStoreConversion.displayValue(storedPounds: weight, unit: live.displayUnit)
            weightText = "\(CoachActionPOSIX.formatDecimal(display)) \(unit)"
        } else {
            weightText = "unset"
        }
        let repsText = live.currentTargetReps.map(String.init) ?? live.recommendedReps
        let catalogPreview = catalogNames.prefix(80).joined(separator: ", ")

        return """
        In-session Carbide workout context. Answer in plain prose for general questions.
        Current exercise: \(live.exerciseName)
        Equipment: \(live.equipmentLabel)
        Unit: \(unit)
        Remaining sets: \(live.remainingSetCount)
        Current target: \(weightText) × \(repsText)
        Catalog names you may swap to (use these exact names or IDs): \(catalogPreview)

        When you recommend a swap, a target change, or warm-up sets, keep the readable advice and append one fenced JSON block:
        ```json
        {"schemaVersion":1,"reply":"same advice","inSessionAction":{"type":"swap_exercise|adjust_target|add_warmup_sets","exerciseName":"catalog name","exerciseId":"optional uuid","targetWeight":0,"targetReps":8,"unit":"\(unit)","warmupCount":2,"warmupSets":[{"weight":0,"reps":8}]}}
        ```
        Use only catalog exercises. Keep weights and reps inside normal gym bounds. Omit the block when no action applies. Never auto-apply. This is not medical advice.
        """
    }
}
