//
//  ReadinessDailyPlanAdjuster.swift
//  FitLog
//
//  Pure, deterministic daily-plan adjustment from readiness. No entitlement checks,
//  network, or model calls. Never mutates a stored workout.
//

import Foundation

struct AdjustmentReason: Equatable, Sendable {
    enum Direction: String, Equatable, Sendable {
        case drag
        case support
        case neutral
    }

    let component: ReadinessComponentKind
    let signalText: String
    let direction: Direction
}

struct ReadinessDailyPlanAdjustment: Equatable, Sendable {
    enum Mode: String, Equatable, Codable, Sendable {
        case asPlanned
        case pushReady
        case moderateIntensity
        case lighterVolume
        case recoveryDay
        case insufficientData
    }

    enum DataBasis: Equatable, Sendable {
        /// Sleep, HRV, and resting HR were all available.
        case fullHealth
        /// At least one HealthKit signal was available. The payload is the missing kinds.
        case partialHealth([ReadinessComponentKind])
        case trainingLoadOnly
        case none
    }

    enum Confidence: String, Equatable, Codable, Sendable {
        case high
        case medium
        case low
    }

    static let insufficientDataWhy = "Not enough data yet to tune today. Log a few workouts, or connect Apple Health, and we'll adjust from your recovery."
    static let trainingLoadOnlyNote = "Based on your recent training load only."
    static let limitedDataNote = "Based on limited data."
    static let medicalFooter = "General fitness guidance — not medical advice."
    static let pushReadyHeadline = "Good day to go for the top of your rep targets."
    static let asPlannedHeadline = "Train as planned."

    let mode: Mode
    /// Always `<= 1.0`. Readiness never adds sets.
    let setMultiplier: Double
    let targetRPEDelta: Double
    let headline: String
    let reasons: [AdjustmentReason]
    /// Display names of missing HealthKit signals only. Never values.
    let missingHealthSignals: [String]
    let dataBasis: DataBasis
    let confidence: Confidence
    /// Extra sentences for the "why" (limited data, training-load-only, recovery suggestion).
    let notes: [String]

    func adjustedSets(for plannedSets: Int) -> Int {
        Self.adjustedSetCount(plannedSets: plannedSets, multiplier: setMultiplier)
    }

    static func adjustedSetCount(plannedSets: Int, multiplier: Double) -> Int {
        let scaled = Double(max(0, plannedSets)) * multiplier
        return max(1, Int(ceil(scaled)))
    }

    var missingHealthNote: String? {
        Self.missingHealthSentence(missingHealthSignals)
    }

    /// Show the target toggle when today's suggestion can change sets or effort,
    /// and always when an overlay is already active so the user can revert.
    func showsTargetToggle(overlayActive: Bool) -> Bool {
        if overlayActive { return true }
        return mode != .insufficientData
            && (setMultiplier < 0.999 || targetRPEDelta != 0 || mode == .recoveryDay)
    }

    /// Headline, reasons, notes, and the missing-signal sentence. Used by tests and VoiceOver.
    var explanationText: String {
        var parts = [headline]
        parts.append(contentsOf: reasons.map(\.signalText))
        parts.append(contentsOf: notes)
        if let missingHealthNote {
            parts.append(missingHealthNote)
        }
        return parts.joined(separator: " ")
    }

    static func intensityHint(rpeDelta: Double) -> String? {
        if rpeDelta <= -2 {
            return "~2 RPE easier"
        }
        if rpeDelta <= -1 {
            return "Keep ~1 RPE in reserve more than usual"
        }
        return nil
    }

    static func setsBadge(planned: Int, multiplier: Double) -> String {
        let adjusted = adjustedSetCount(plannedSets: planned, multiplier: multiplier)
        if adjusted == planned {
            return "\(planned) sets"
        }
        return "\(planned) sets → \(adjusted) sets"
    }

    /// Planned vs displayed set totals. Each strength exercise is rounded on its own, and cardio keeps its stored count, matching the logger.
    static func totalSetsLine(exercises: [WorkoutExercise], multiplier: Double) -> String? {
        let totals = summedSets(exercises: exercises, multiplier: multiplier)
        guard totals.planned > 0, totals.adjusted != totals.planned else { return nil }
        return "\(totals.planned) → \(totals.adjusted) sets"
    }

    static func summedSets(exercises: [WorkoutExercise], multiplier: Double) -> (planned: Int, adjusted: Int) {
        var planned = 0
        var adjusted = 0
        for exercise in exercises {
            let sets = exercise.recommendedSets
            guard sets > 0 else { continue }
            planned += sets
            if exercise.effectiveCardioPrescription != nil || multiplier >= 0.999 {
                adjusted += sets
            } else {
                adjusted += adjustedSetCount(plannedSets: sets, multiplier: multiplier)
            }
        }
        return (planned, adjusted)
    }

    static func readinessPhrase(for mode: Mode) -> String {
        switch mode {
        case .moderateIntensity:
            return "moderate readiness"
        case .lighterVolume, .recoveryDay:
            return "low readiness"
        case .pushReady:
            return "optimal readiness"
        case .asPlanned, .insufficientData:
            return "readiness"
        }
    }

    static func missingHealthSentence(_ signals: [String]) -> String? {
        guard !signals.isEmpty else { return nil }
        let words = signals.enumerated().map { index, name in
            guard index > 0 else { return name }
            return name.prefix(1).lowercased() + name.dropFirst()
        }
        let joined: String
        switch words.count {
        case 1:
            joined = words[0]
        case 2:
            joined = "\(words[0]) and \(words[1])"
        default:
            let head = words.dropLast().joined(separator: ", ")
            joined = "\(head), and \(words[words.count - 1])"
        }
        let verb = words.count == 1 ? "wasn't" : "weren't"
        return "\(joined) \(verb) available today."
    }
}

enum ReadinessDailyPlanAdjuster {
    private static let healthKinds: [ReadinessComponentKind] = [.hrv, .restingHeartRate, .sleep]

    /// Deterministic adjustment. `plannedWorkout` and `hasDynamicProgram` are accepted so callers
    /// can pass today's plan; this function never writes to either.
    static func adjust(
        score: ReadinessScore?,
        inputs: ReadinessInputs,
        completedSessionCount: Int,
        plannedWorkout: Workout?,
        hasDynamicProgram: Bool
    ) -> ReadinessDailyPlanAdjustment {
        if score == nil, completedSessionCount > 0 {
            let loadInputs = trainingLoadOnlyInputs(from: inputs)
            let synthetic = ReadinessScoreCalculator.calculate(inputs: loadInputs, dayKey: "training-load")
            return makeAdjustment(
                score: synthetic,
                inputs: loadInputs,
                plannedWorkout: plannedWorkout,
                hasDynamicProgram: hasDynamicProgram,
                forcedBasis: .trainingLoadOnly,
                forcedConfidence: .low
            )
        }

        if isInsufficient(score: score, completedSessionCount: completedSessionCount) {
            return insufficientData()
        }

        return makeAdjustment(
            score: score ?? ReadinessScore.placeholder(dayKey: "none"),
            inputs: inputs,
            plannedWorkout: plannedWorkout,
            hasDynamicProgram: hasDynamicProgram,
            forcedBasis: nil,
            forcedConfidence: nil
        )
    }

    // MARK: - Rules

    private static func isInsufficient(score: ReadinessScore?, completedSessionCount: Int) -> Bool {
        guard let score else { return true }
        if isPlaceholder(score) { return true }
        if score.availableComponentCount == 0, completedSessionCount == 0 { return true }
        return false
    }

    private static func isPlaceholder(_ score: ReadinessScore) -> Bool {
        score.score == 0 && score.components.isEmpty
    }

    private static func trainingLoadOnlyInputs(from inputs: ReadinessInputs) -> ReadinessInputs {
        ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: inputs.recentHardSets,
            typicalHardSets72h: inputs.typicalHardSets72h
        )
    }

    private static func insufficientData() -> ReadinessDailyPlanAdjustment {
        ReadinessDailyPlanAdjustment(
            mode: .insufficientData,
            setMultiplier: 1.0,
            targetRPEDelta: 0,
            headline: ReadinessDailyPlanAdjustment.asPlannedHeadline,
            reasons: [],
            missingHealthSignals: [],
            dataBasis: .none,
            confidence: .low,
            notes: [ReadinessDailyPlanAdjustment.insufficientDataWhy]
        )
    }

    private static func makeAdjustment(
        score: ReadinessScore,
        inputs: ReadinessInputs,
        plannedWorkout: Workout?,
        hasDynamicProgram: Bool,
        forcedBasis: ReadinessDailyPlanAdjustment.DataBasis?,
        forcedConfidence: ReadinessDailyPlanAdjustment.Confidence?
    ) -> ReadinessDailyPlanAdjustment {
        let basis = forcedBasis ?? dataBasis(for: score.components)
        let available = score.components.filter(\.isAvailable)
        let confidence = forcedConfidence ?? confidenceLevel(availableCount: available.count, basis: basis)

        var mode: ReadinessDailyPlanAdjustment.Mode
        var multiplier: Double
        var rpeDelta: Double

        switch score.score {
        case ..<45:
            mode = .lighterVolume
            multiplier = 0.5
            rpeDelta = -2
            if recoveryIsSuggested(inputs: inputs, components: score.components) {
                mode = .recoveryDay
            }
        case 45..<65:
            mode = .moderateIntensity
            multiplier = 1.0
            rpeDelta = -1
            if available.contains(where: { $0.score <= 40 }) {
                multiplier = 0.75
            }
        case 65..<80:
            mode = .asPlanned
            multiplier = 1.0
            rpeDelta = 0
        default:
            mode = .pushReady
            multiplier = 1.0
            rpeDelta = 0
        }

        if confidence == .low {
            if mode == .recoveryDay {
                mode = .lighterVolume
            }
            if multiplier < 0.75 {
                multiplier = 0.75
            }
        }

        // Readiness may ease the day. It never adds volume.
        multiplier = min(1.0, multiplier)

        let missing = missingHealthNames(basis: basis)
        return ReadinessDailyPlanAdjustment(
            mode: mode,
            setMultiplier: multiplier,
            targetRPEDelta: rpeDelta,
            headline: headline(mode: mode, multiplier: multiplier),
            reasons: reasons(from: available, inputs: inputs),
            missingHealthSignals: missing,
            dataBasis: basis,
            confidence: confidence,
            notes: notes(
                mode: mode,
                basis: basis,
                confidence: confidence,
                plannedWorkout: plannedWorkout,
                hasDynamicProgram: hasDynamicProgram
            )
        )
    }

    private static func dataBasis(for components: [ReadinessComponent]) -> ReadinessDailyPlanAdjustment.DataBasis {
        let available = components.filter(\.isAvailable).map(\.kind)
        let availableHealth = healthKinds.filter { available.contains($0) }
        let missingHealth = healthKinds.filter { !available.contains($0) }
        if availableHealth.count == healthKinds.count {
            return .fullHealth
        }
        if availableHealth.isEmpty {
            return available.contains(.trainingLoad) ? .trainingLoadOnly : .none
        }
        return .partialHealth(missingHealth)
    }

    private static func confidenceLevel(
        availableCount: Int,
        basis: ReadinessDailyPlanAdjustment.DataBasis
    ) -> ReadinessDailyPlanAdjustment.Confidence {
        if basis == .trainingLoadOnly {
            return .low
        }
        switch availableCount {
        case 3...:
            return .high
        case 2:
            return .medium
        default:
            return .low
        }
    }

    /// High training load and short sleep, and both signals are actually present.
    private static func recoveryIsSuggested(
        inputs: ReadinessInputs,
        components: [ReadinessComponent]
    ) -> Bool {
        let loadAvailable = components.contains { $0.kind == .trainingLoad && $0.isAvailable }
        let sleepAvailable = components.contains { $0.kind == .sleep && $0.isAvailable }
        guard loadAvailable, sleepAvailable else { return false }
        guard let sleepHours = inputs.sleepHours, sleepHours < 6 else { return false }
        let typical = max(inputs.typicalHardSets72h, 1)
        let ratio = Double(inputs.recentHardSets) / typical
        return ratio >= 1.8
    }

    private static func missingHealthNames(basis: ReadinessDailyPlanAdjustment.DataBasis) -> [String] {
        guard case .partialHealth(let missing) = basis else { return [] }
        return missing.map(\.displayTitle)
    }

    private static func reasons(
        from available: [ReadinessComponent],
        inputs: ReadinessInputs
    ) -> [AdjustmentReason] {
        let ranked = available.sorted { lhs, rhs in
            let leftDrag = lhs.weight * (100 - lhs.score)
            let rightDrag = rhs.weight * (100 - rhs.score)
            if leftDrag != rightDrag { return leftDrag > rightDrag }
            return lhs.kind.rawValue < rhs.kind.rawValue
        }
        return ranked.prefix(3).map { component in
            AdjustmentReason(
                component: component.kind,
                signalText: signalText(for: component, inputs: inputs),
                direction: direction(for: component.score)
            )
        }
    }

    private static func signalText(for component: ReadinessComponent, inputs: ReadinessInputs) -> String {
        if component.kind == .hrv, shouldDescribeHRVBaselineAsBuilding(component: component, inputs: inputs) {
            return "HRV baseline still building"
        }
        return component.detail
    }

    /// Rewrite HRV copy only when this refresh actually has a sample and no baseline.
    /// A cached score whose inputs failed to reload keeps the stored detail, including any percent delta.
    private static func shouldDescribeHRVBaselineAsBuilding(
        component: ReadinessComponent,
        inputs: ReadinessInputs
    ) -> Bool {
        let hasCurrent = (inputs.hrvSDNNMs ?? 0) > 0
        let baseline = inputs.hrvBaselineMs ?? 0
        if hasCurrent {
            return baseline <= 0
        }
        return component.detail.localizedCaseInsensitiveContains("building")
    }

    private static func direction(for score: Double) -> AdjustmentReason.Direction {
        if score <= 60 { return .drag }
        if score >= 75 { return .support }
        return .neutral
    }

    private static func headline(mode: ReadinessDailyPlanAdjustment.Mode, multiplier: Double) -> String {
        switch mode {
        case .insufficientData, .asPlanned:
            return ReadinessDailyPlanAdjustment.asPlannedHeadline
        case .pushReady:
            return ReadinessDailyPlanAdjustment.pushReadyHeadline
        case .moderateIntensity:
            if multiplier < 0.999 {
                return "Adjusted for moderate readiness."
            }
            return "Train as planned, but keep more in reserve."
        case .lighterVolume:
            return "Lighter volume today."
        case .recoveryDay:
            return "Consider a rest or technique day."
        }
    }

    private static func notes(
        mode: ReadinessDailyPlanAdjustment.Mode,
        basis: ReadinessDailyPlanAdjustment.DataBasis,
        confidence: ReadinessDailyPlanAdjustment.Confidence,
        plannedWorkout: Workout?,
        hasDynamicProgram: Bool
    ) -> [String] {
        var lines: [String] = []
        if basis == .trainingLoadOnly {
            lines.append(ReadinessDailyPlanAdjustment.trainingLoadOnlyNote)
        }
        if confidence == .low, mode != .insufficientData {
            lines.append(ReadinessDailyPlanAdjustment.limitedDataNote)
        }
        if mode == .recoveryDay {
            lines.append(recoveryNote(plannedWorkout: plannedWorkout, hasDynamicProgram: hasDynamicProgram))
        }
        return lines
    }

    private static func recoveryNote(plannedWorkout: Workout?, hasDynamicProgram: Bool) -> String {
        let name = plannedWorkout?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty {
            return "\(name) stays scheduled. This suggests a rest or technique day and does not change your plan."
        }
        if hasDynamicProgram {
            return "Your program keeps today's workout. This suggests a rest or technique day and does not change your plan."
        }
        return "This suggests a rest or technique day. It does not change your plan."
    }
}
