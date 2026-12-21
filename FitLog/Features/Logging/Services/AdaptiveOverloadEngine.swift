//
//  AdaptiveOverloadEngine.swift
//  FitLog
//
//  Deterministic progressive-overload and deload recommendations from recent
//  working sets, optional RPE, optional measured readiness, and block context.
//  Foundation only — no persistence, UI, or HealthKit reads.
//

import Foundation

// MARK: - Domain Sendable / Equatable bridges
// LoggedSet and related Models.swift types are not marked Sendable on main.
// These extensions keep the engine Sendable without changing schema files.

extension MuscleGroup: Sendable {}
extension ExerciseRole: Sendable {}
extension MovementPattern: Sendable {}
extension ExerciseConfigurationOption: Sendable {}
extension Exercise: Sendable {}
extension ExerciseSetType: Sendable {}
extension DropSetSegment: Sendable {}

extension LoggedSet: Equatable, Sendable {
    static func == (lhs: LoggedSet, rhs: LoggedSet) -> Bool {
        lhs.id == rhs.id
            && lhs.weight == rhs.weight
            && lhs.reps == rhs.reps
            && lhs.restTime == rhs.restTime
            && lhs.timestamp == rhs.timestamp
            && lhs.setType == rhs.setType
            && lhs.configuration == rhs.configuration
            && lhs.dropSegments == rhs.dropSegments
            && lhs.rpe == rhs.rpe
            && lhs.cardioMetrics == rhs.cardioMetrics
    }
}

extension BlockContext {
    /// `BlockContext` stores `isDeloadBlock`; scheduled deload weeks use that flag
    /// or a deload-focused block. Mid-block `deloadWeekNumber` is not on this type.
    var isDeloadWeek: Bool {
        isDeloadBlock || focus.kind == .deload
    }
}

// MARK: - RPE ↔ RIR

enum AdaptiveEffortMapping {
    /// `RIR = 10 − RPE`, clamped to `0...5`.
    static func rir(fromRPE rpe: Double) -> Double {
        min(5.0, max(0.0, 10.0 - rpe))
    }

    static func rpe(fromRIR rir: Double) -> Double {
        min(10.0, max(5.0, 10.0 - rir))
    }

    /// `RPE <= 7.5` (`RIR >= 2.5`) — room to push.
    static func isSubmaximal(rpe: Double) -> Bool { rpe <= 7.5 }

    /// `7.5 < RPE <= 8.5` — productive target zone.
    static func isProductive(rpe: Double) -> Bool { rpe > 7.5 && rpe <= 8.5 }

    /// `RPE >= 9.0` (`RIR <= 1.0`) — high strain / near failure.
    static func isHighStrain(rpe: Double) -> Bool { rpe >= 9.0 }
}

// MARK: - Session snapshot

struct ExerciseSessionSnapshot: Equatable, Sendable {
    var date: Date
    /// Working sets only (`countsTowardLoadPRMetrics`); warm-ups are excluded.
    var workingSets: [LoggedSet]

    init(date: Date, workingSets: [LoggedSet]) {
        self.date = date
        self.workingSets = workingSets.filter(\.countsTowardLoadPRMetrics)
    }

    /// Builds a snapshot from every logged set, keeping only load/PR working sets.
    static func fromLoggedSets(date: Date, sets: [LoggedSet]) -> ExerciseSessionSnapshot {
        ExerciseSessionSnapshot(date: date, workingSets: sets)
    }

    var topWeightLb: Double {
        workingSets.map(\.weight).max() ?? 0
    }

    var meanReps: Double {
        guard !workingSets.isEmpty else { return 0 }
        let total = workingSets.reduce(0) { $0 + $1.reps }
        return Double(total) / Double(workingSets.count)
    }

    /// Nil when no working set logged RPE. Never fabricated.
    var meanRPE: Double? {
        let values = workingSets.compactMap(\.rpe)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    var meanRIR: Double? {
        meanRPE.map { AdaptiveEffortMapping.rir(fromRPE: $0) }
    }

    /// Best Epley estimate: `weight * (1 + reps / 30)`.
    var bestEst1RM: Double {
        workingSets.map { set in
            set.weight * (1.0 + Double(set.reps) / 30.0)
        }.max() ?? 0
    }

    var lastReps: Int {
        let top = topWeightLb
        let topSets = workingSets.filter { abs($0.weight - top) < 0.000_1 }
        if let best = topSets.map(\.reps).max() { return best }
        return Int(meanReps.rounded())
    }

    var workingSetCount: Int { workingSets.count }
}

// MARK: - Trend / recommendation kinds

enum AdaptiveProgressionTrend: String, Equatable, Sendable {
    case readyToProgress
    case progressing
    case plateaued
    case regressed
    case insufficientData
    case stable
}

enum AdaptiveOverloadKind: String, Equatable, Codable, Sendable, CaseIterable {
    case deload
    case proactiveDeload
    case holdOrReduce
    case increaseLoad
    case increaseReps
    case techniqueReset
    case maintain
}

struct AdaptiveFactor: Equatable, Codable, Sendable {
    enum Source: String, Equatable, Codable, Sendable {
        case performance
        case rpeRir
        case readiness
        case periodization
    }

    var source: Source
    var summary: String
}

struct AdaptiveOverloadRecommendation: Equatable, Codable, Sendable {
    var kind: AdaptiveOverloadKind
    var targetWeightLb: Double
    var targetReps: Int
    var targetSets: Int
    var targetRPE: Double
    var headline: String
    var factors: [AdaptiveFactor]
    var confidence: ReadinessDailyPlanAdjustment.Confidence
    var disclaimer: String

    var targetRIR: Double {
        AdaptiveEffortMapping.rir(fromRPE: targetRPE)
    }
}

// MARK: - Input

struct AdaptiveOverloadInput: Sendable {
    var exercise: Exercise
    var targetRepRange: ClosedRange<Int>
    /// Last 2–4 completed sessions, newest first.
    var recentSessions: [ExerciseSessionSnapshot]
    var readiness: ReadinessScore?
    var readinessAdjustment: ReadinessDailyPlanAdjustment?
    var blockContext: BlockContext?
    var displayUnit: WeightDisplayUnit
    var now: Date

    init(
        exercise: Exercise,
        targetRepRange: ClosedRange<Int>,
        recentSessions: [ExerciseSessionSnapshot],
        readiness: ReadinessScore? = nil,
        readinessAdjustment: ReadinessDailyPlanAdjustment? = nil,
        blockContext: BlockContext? = nil,
        displayUnit: WeightDisplayUnit = .pounds,
        now: Date
    ) {
        self.exercise = exercise
        self.targetRepRange = targetRepRange
        self.recentSessions = recentSessions
        self.readiness = readiness
        self.readinessAdjustment = readinessAdjustment
        self.blockContext = blockContext
        self.displayUnit = displayUnit
        self.now = now
    }

    /// Parses `"8-12"`, `"8–12"`, or a single integer. Falls back to `6...10`
    /// for compounds and `8...12` for accessory / isolation work.
    static func parseTargetRepRange(
        _ recommendedReps: String,
        exerciseRole: ExerciseRole
    ) -> ClosedRange<Int> {
        let normalized = recommendedReps
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: " to ", with: "-")
        let parts = normalized
            .split(separator: "-")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { $0 > 0 }
        if parts.count >= 2 {
            let low = min(parts[0], parts[1])
            let high = max(parts[0], parts[1])
            return low...high
        }
        if let single = parts.first {
            return single...single
        }
        switch exerciseRole {
        case .compound:
            return 6...10
        case .accessory, .isolation:
            return 8...12
        }
    }
}

// MARK: - Comeback

extension AdaptiveOverloadEngine {
    /// Comeback ramp depends only on dates and logged working sets.
    /// Missing RPE or Apple Health / readiness never changes the tier.
    enum ComebackTier: Equatable, Sendable {
        case none
        case short // 14-27 days
        case long  // 28+ days
    }

    /// Calendar days since the newest snapshot of any kind, or `nil` when no
    /// usable working-set session exists. Matches `recommend`'s date basis.
    static func comebackDays(
        recentSessions: [ExerciseSessionSnapshot],
        now: Date,
        calendar: Calendar = .current
    ) -> Int? {
        let usableSessions = Array(
            recentSessions.filter { !$0.workingSets.isEmpty }.prefix(4)
        )
        guard usableSessions.first != nil else { return nil }
        let mostRecentSessionDate = recentSessions.map(\.date).max()
        return daysSince(mostRecentSessionDate, now: now, calendar: calendar)
    }

    static func comebackTier(
        recentSessions: [ExerciseSessionSnapshot],
        now: Date,
        calendar: Calendar = .current
    ) -> ComebackTier {
        guard let days = comebackDays(
            recentSessions: recentSessions,
            now: now,
            calendar: calendar
        ) else {
            return .none
        }
        if days >= 28 { return .long }
        if days >= 14 { return .short }
        return .none
    }
}

// MARK: - Engine

enum AdaptiveOverloadEngine {
    static let healthKitUnavailableFactor =
        "Apple Health readiness unavailable — target based on recent sets."

    static func recommend(
        _ input: AdaptiveOverloadInput,
        calendar: Calendar = Calendar(identifier: .gregorian),
        incrementConfiguration: LoadIncrementConfiguration = .default
    ) -> AdaptiveOverloadRecommendation {
        let usableSessions = Array(
            input.recentSessions.filter { !$0.workingSets.isEmpty }.prefix(4)
        )
        let latest = usableSessions.first
        // A recent failure-only, timed, or warm-up session still counts as training.
        // Measure the break from the newest snapshot date, not only load/PR working sets.
        let comeback = comebackTier(
            recentSessions: input.recentSessions,
            now: input.now,
            calendar: calendar
        )
        let daysSinceLastSession = comebackDays(
            recentSessions: input.recentSessions,
            now: input.now,
            calendar: calendar
        ) ?? 0
        let range = input.targetRepRange
        let measuredReadiness = measuredScore(input.readiness)
        let band = measuredReadiness?.band
        let trend = progressionTrend(sessions: usableSessions, range: range)
        let latestRPE = latest?.meanRPE
        let lastReps = latest?.lastReps ?? range.lowerBound
        let lastSets = max(1, latest?.workingSetCount ?? 3)
        let topWeight = latest?.topWeightLb ?? 0

        var factors: [AdaptiveFactor] = []
        if measuredReadiness == nil {
            factors.append(
                AdaptiveFactor(source: .readiness, summary: healthKitUnavailableFactor)
            )
        }

        let kind: AdaptiveOverloadKind
        let targetWeight: Double
        let targetReps: Int
        let targetSets: Int
        let targetRPE: Double
        let headline: String

        if input.blockContext?.isDeloadWeek == true {
            kind = .deload
            targetWeight = snapTarget(
                topWeight * 0.88,
                input: input,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: topWeight
            )
            targetReps = lastReps
            targetSets = reducedSets(lastSets)
            targetRPE = 6.5
            headline = "Scheduled deload — lighter load, fewer sets."
            factors.append(
                AdaptiveFactor(source: .periodization, summary: "Block deload week")
            )
        } else if comeback != .none {
            kind = .holdOrReduce
            let longBreak = comeback == .long
            targetWeight = snapTarget(
                topWeight * (longBreak ? 0.85 : 0.90),
                input: input,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: topWeight
            )
            targetReps = range.lowerBound
            targetSets = reducedSets(lastSets)
            targetRPE = longBreak ? 6.5 : 7.0
            headline = longBreak
                ? "Welcome back — start light and rebuild momentum."
                : "Welcome back — ease in with a lighter comeback load."
            factors.append(
                AdaptiveFactor(
                    source: .performance,
                    summary: "Returning after \(daysSinceLastSession)-day break"
                )
            )
        } else if shouldProactiveDeload(
            trend: trend,
            sessionCount: usableSessions.count,
            meanRPE: latestRPE,
            band: band
        ) {
            kind = .proactiveDeload
            targetWeight = snapTarget(
                topWeight * 0.88,
                input: input,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: topWeight
            )
            targetReps = range.lowerBound
            targetSets = reducedSets(lastSets)
            targetRPE = 7.0
            headline = "Proactive deload — back off load and volume."
            factors.append(
                AdaptiveFactor(source: .performance, summary: trend == .regressed ? "Performance regressed" : "Plateau with high strain")
            )
        } else if band == .low {
            kind = .holdOrReduce
            targetWeight = snapTarget(
                topWeight * 0.95,
                input: input,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: topWeight
            )
            let mid = (range.lowerBound + range.upperBound) / 2
            targetReps = min(max(lastReps, range.lowerBound), mid)
            let multiplier = input.readinessAdjustment?.setMultiplier ?? 0.75
            targetSets = max(1, Int(ceil(Double(lastSets) * multiplier)))
            targetRPE = 7.5
            headline = "Low readiness — hold or slightly reduce."
            factors.append(
                AdaptiveFactor(source: .readiness, summary: "Low readiness")
            )
        } else if trend == .readyToProgress
            && band != .low
            && (band != .moderate || (latestRPE ?? 8.0) <= 8.0)
        {
            kind = .increaseLoad
            let increment = loadIncrementLb(
                exercise: input.exercise,
                lastWeightLb: topWeight,
                lastRPE: latestRPE,
                readinessBand: band,
                displayUnit: input.displayUnit,
                incrementConfiguration: incrementConfiguration
            )
            targetWeight = snapTarget(
                topWeight + increment,
                input: input,
                configuration: incrementConfiguration,
                mode: .nearest,
                currentWeightLb: topWeight,
                increaseEarned: topWeight > 0
            )
            targetReps = range.lowerBound
            targetSets = lastSets
            targetRPE = 8.0
            headline = "Ready to add load and reset reps."
            factors.append(
                AdaptiveFactor(source: .performance, summary: "Hit top of rep range")
            )
        } else if trend == .progressing
            || (trend == .readyToProgress && band == .moderate)
        {
            if lastReps >= range.upperBound {
                kind = .maintain
                targetWeight = snapTarget(
                    topWeight,
                    input: input,
                    configuration: incrementConfiguration,
                    mode: .nearest,
                    currentWeightLb: topWeight
                )
                targetReps = lastReps
                targetSets = lastSets
                targetRPE = 8.0
                headline = "Hold weight and reps at the top of the range."
                factors.append(
                    AdaptiveFactor(source: .performance, summary: "Top of range — hold load")
                )
            } else {
                kind = .increaseReps
                targetWeight = snapTarget(
                    topWeight,
                    input: input,
                    configuration: incrementConfiguration,
                    mode: .nearest,
                    currentWeightLb: topWeight
                )
                targetReps = min(lastReps + 1, range.upperBound)
                targetSets = lastSets
                targetRPE = 8.0
                headline = "Add a rep before jumping load."
                factors.append(
                    AdaptiveFactor(source: .performance, summary: "Progressing — chase reps")
                )
            }
        } else if trend == .plateaued && band != .low {
            kind = .techniqueReset
            targetWeight = snapTarget(
                topWeight * 0.95,
                input: input,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: topWeight
            )
            targetReps = range.upperBound
            targetSets = lastSets
            targetRPE = 8.0
            headline = "Plateau — micro-reset load and own the top of the range."
            factors.append(
                AdaptiveFactor(source: .performance, summary: "Est. 1RM stalled")
            )
        } else {
            kind = .maintain
            targetWeight = snapTarget(
                topWeight,
                input: input,
                configuration: incrementConfiguration,
                mode: .nearest,
                currentWeightLb: topWeight
            )
            targetReps = lastReps == 0 ? range.lowerBound : lastReps
            targetSets = lastSets
            targetRPE = 8.0
            headline = usableSessions.isEmpty
                ? "No recent working sets — start conservative."
                : "Repeat last working load and reps."
            factors.append(
                AdaptiveFactor(source: .performance, summary: "Hold current prescription")
            )
        }

        if let latestRPE {
            let rir = AdaptiveEffortMapping.rir(fromRPE: latestRPE)
            let zone: String
            if AdaptiveEffortMapping.isHighStrain(rpe: latestRPE) {
                zone = "high strain"
            } else if AdaptiveEffortMapping.isSubmaximal(rpe: latestRPE) {
                zone = "submaximal"
            } else {
                zone = "productive"
            }
            factors.append(
                AdaptiveFactor(
                    source: .rpeRir,
                    summary: String(
                        format: "Last RPE %.1f · RIR %.1f (%@)",
                        locale: Locale(identifier: "en_US_POSIX"),
                        latestRPE,
                        rir,
                        zone
                    )
                )
            )
        }

        if let measuredReadiness, band != .low {
            factors.append(
                AdaptiveFactor(
                    source: .readiness,
                    summary: measuredReadiness.band.displayTitle
                )
            )
        }

        let trimmedFactors = Array(uniqueFactors(factors).prefix(3))
        let confidence = recommendationConfidence(
            sessions: usableSessions,
            meanRPE: latestRPE,
            measuredReadiness: measuredReadiness,
            adjustment: input.readinessAdjustment
        )

        return AdaptiveOverloadRecommendation(
            kind: kind,
            targetWeightLb: targetWeight,
            targetReps: max(1, targetReps),
            targetSets: max(1, targetSets),
            targetRPE: targetRPE,
            headline: headline,
            factors: trimmedFactors.isEmpty
                ? [AdaptiveFactor(source: .performance, summary: "Recent working sets")]
                : trimmedFactors,
            confidence: confidence,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
    }

    // MARK: Trend

    static func progressionTrend(
        sessions: [ExerciseSessionSnapshot],
        range: ClosedRange<Int>
    ) -> AdaptiveProgressionTrend {
        let usable = sessions.filter { !$0.workingSets.isEmpty }
        guard let latest = usable.first else { return .insufficientData }

        if usable.count >= 2, isRegressed(sessions: usable, range: range) {
            return .regressed
        }
        if usable.count >= 3, isPlateaued(sessions: usable) {
            return .plateaued
        }
        if hitTopOfRange(latest, range: range), latest.meanRPE == nil || (latest.meanRPE ?? 0) <= 8.5 {
            return .readyToProgress
        }
        if usable.count >= 2, isProgressing(latest: latest, prior: usable[1], range: range) {
            return .progressing
        }
        if usable.count < 2 {
            return .insufficientData
        }
        return .stable
    }

    // MARK: Increments

    static func loadIncrementLb(
        exercise: Exercise,
        lastWeightLb: Double,
        lastRPE: Double?,
        readinessBand: ReadinessBand?,
        displayUnit: WeightDisplayUnit,
        incrementConfiguration: LoadIncrementConfiguration = .default
    ) -> Double {
        _ = lastRPE
        _ = readinessBand
        if lastWeightLb <= 0,
           EquipmentLoadIncrementResolver.profile(for: exercise) == .bodyweightAssisted {
            return 0
        }
        return EquipmentLoadIncrementResolver.resolvedIncrementStoredPounds(
            exercise: exercise,
            unit: displayUnit,
            configuration: incrementConfiguration
        )
    }

    // MARK: Private helpers

    private static func measuredScore(_ readiness: ReadinessScore?) -> ReadinessScore? {
        guard let readiness, readiness.isMeasured else { return nil }
        return readiness
    }

    /// Calendar days from the latest usable session to `now`. Future timestamps clamp to 0.
    fileprivate static func daysSince(_ date: Date?, now: Date, calendar: Calendar) -> Int {
        guard let date else { return 0 }
        let start = calendar.startOfDay(for: date)
        let end = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        return max(0, days)
    }

    private static func shouldProactiveDeload(
        trend: AdaptiveProgressionTrend,
        sessionCount: Int,
        meanRPE: Double?,
        band: ReadinessBand?
    ) -> Bool {
        let rpe = meanRPE ?? 0
        if trend == .regressed && (rpe >= 9.0 || band == .low) {
            return true
        }
        if trend == .plateaued && sessionCount >= 3 && rpe >= 9.0 && band == .low {
            return true
        }
        return false
    }

    private static func isRegressed(
        sessions: [ExerciseSessionSnapshot],
        range: ClosedRange<Int>
    ) -> Bool {
        let recent = Array(sessions.prefix(3))
        if recent.count >= 2 {
            let failed = recent.prefix(2).allSatisfy { failedLowerBound($0, range: range) }
            if failed { return true }
        }
        guard sessions.count >= 3 else { return false }
        let newest = sessions[0].bestEst1RM
        let mid = sessions[1].bestEst1RM
        let older = sessions[2].bestEst1RM
        let decliningPair = newest < mid && mid < older
        let baseline = older
        guard baseline > 0 else { return decliningPair }
        let drop = (newest - baseline) / baseline
        if drop < -0.025 && newest < mid {
            return true
        }
        if sessions.count >= 4 {
            let oldest = sessions[3].bestEst1RM
            if oldest > 0, (newest - oldest) / oldest < -0.025, newest < sessions[1].bestEst1RM {
                return true
            }
        }
        return false
    }

    private static func isPlateaued(sessions: [ExerciseSessionSnapshot]) -> Bool {
        let window = Array(sessions.prefix(3))
        guard window.count >= 3 else { return false }
        for index in 0..<(window.count - 1) {
            let newer = window[index]
            let older = window[index + 1]
            let baseline = max(older.bestEst1RM, 0.000_1)
            let change = abs(newer.bestEst1RM - older.bestEst1RM) / baseline
            if change > 0.015 { return false }
            if newer.topWeightLb > older.topWeightLb + 0.000_1 { return false }
            if newer.meanReps > older.meanReps + 0.000_1 { return false }
        }
        return true
    }

    private static func isProgressing(
        latest: ExerciseSessionSnapshot,
        prior: ExerciseSessionSnapshot,
        range: ClosedRange<Int>
    ) -> Bool {
        if hitTopOfRange(latest, range: range) { return false }
        let priorRM = prior.bestEst1RM
        if priorRM > 0, (latest.bestEst1RM - priorRM) / priorRM > 0.01 {
            return true
        }
        if abs(latest.topWeightLb - prior.topWeightLb) < 0.000_1, latest.meanReps > prior.meanReps {
            return true
        }
        return false
    }

    private static func hitTopOfRange(_ session: ExerciseSessionSnapshot, range: ClosedRange<Int>) -> Bool {
        guard !session.workingSets.isEmpty else { return false }
        let hits = session.workingSets.filter { $0.reps >= range.upperBound }.count
        return Double(hits) / Double(session.workingSets.count) >= 0.5
    }

    private static func failedLowerBound(_ session: ExerciseSessionSnapshot, range: ClosedRange<Int>) -> Bool {
        guard !session.workingSets.isEmpty else { return false }
        let misses = session.workingSets.filter { $0.reps < range.lowerBound }.count
        return Double(misses) / Double(session.workingSets.count) >= 0.5
    }

    private static func snapTarget(
        _ storedPounds: Double,
        input: AdaptiveOverloadInput,
        configuration: LoadIncrementConfiguration,
        mode: LoadSnapMode,
        currentWeightLb: Double,
        increaseEarned: Bool = false
    ) -> Double {
        EquipmentLoadIncrementResolver.snapStoredPounds(
            storedPounds,
            exercise: input.exercise,
            unit: input.displayUnit,
            configuration: configuration,
            mode: mode,
            currentWeightLb: currentWeightLb,
            increaseEarned: increaseEarned
        )
    }

    private static func reducedSets(_ sets: Int) -> Int {
        max(1, Int((Double(sets) * 0.6).rounded()))
    }

    private static func uniqueFactors(_ factors: [AdaptiveFactor]) -> [AdaptiveFactor] {
        var seen = Set<String>()
        var result: [AdaptiveFactor] = []
        for factor in factors {
            let key = "\(factor.source.rawValue)|\(factor.summary)"
            if seen.insert(key).inserted {
                result.append(factor)
            }
        }
        return result
    }

    private static func recommendationConfidence(
        sessions: [ExerciseSessionSnapshot],
        meanRPE: Double?,
        measuredReadiness: ReadinessScore?,
        adjustment: ReadinessDailyPlanAdjustment?
    ) -> ReadinessDailyPlanAdjustment.Confidence {
        var confidence: ReadinessDailyPlanAdjustment.Confidence
        if let adjustment {
            confidence = adjustment.confidence
        } else if sessions.count >= 3, meanRPE != nil, measuredReadiness != nil {
            confidence = .high
        } else if sessions.count >= 2, meanRPE != nil || measuredReadiness != nil {
            confidence = .medium
        } else {
            confidence = .low
        }

        // Missing RPE is neutral. Drop one tier only when HealthKit is also absent.
        if meanRPE == nil, measuredReadiness == nil {
            confidence = lowered(confidence)
        }
        if sessions.count < 2 {
            confidence = lowered(confidence)
        }
        return confidence
    }

    private static func lowered(
        _ confidence: ReadinessDailyPlanAdjustment.Confidence
    ) -> ReadinessDailyPlanAdjustment.Confidence {
        switch confidence {
        case .high: return .medium
        case .medium: return .low
        case .low: return .low
        }
    }
}
