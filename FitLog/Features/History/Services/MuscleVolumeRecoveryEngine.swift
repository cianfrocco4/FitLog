//
//  MuscleVolumeRecoveryEngine.swift
//  FitLog
//
//  Weekly hypertrophy volume vs MEV/MAV/MRV landmarks and per-muscle recovery.
//  Foundation only — deterministic, injectable clock and calendar.
//

import Foundation

// MARK: - Canonical groups

enum CanonicalMuscleGroup: String, CaseIterable, Codable, Sendable {
    case chest
    case back
    case quads
    case hamstrings
    case glutes
    case shoulders
    case biceps
    case triceps
    case calves
    case core

    var displayName: String {
        switch self {
        case .chest: return "Chest"
        case .back: return "Back"
        case .quads: return "Quads"
        case .hamstrings: return "Hamstrings"
        case .glutes: return "Glutes"
        case .shoulders: return "Shoulders"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .calves: return "Calves"
        case .core: return "Core"
        }
    }

    /// Maps every `MuscleGroup` case. Neck / other are excluded from the 10 hypertrophy cards.
    static func canonical(for muscle: MuscleGroup) -> CanonicalMuscleGroup? {
        switch muscle {
        case .chest, .upperChest, .lowerChest, .serratusAnterior:
            return .chest
        case .lats, .upperBack, .midBack, .rhomboids, .traps, .lowerBack:
            return .back
        case .quads, .hipFlexors, .adductors:
            return .quads
        case .hamstrings, .posteriorChain:
            return .hamstrings
        case .glutes, .abductors:
            return .glutes
        case .frontDelts, .sideDelts, .rearDelts, .rotatorCuff:
            return .shoulders
        case .biceps, .brachialis, .forearms:
            return .biceps
        case .triceps:
            return .triceps
        case .calves, .soleus:
            return .calves
        case .abs, .lowerAbs, .obliques, .core:
            return .core
        case .neck, .other:
            return nil
        }
    }

    var landmarks: VolumeLandmarks {
        switch self {
        case .chest:
            return VolumeLandmarks(mev: 8, mavUpper: 18, highUpper: 22)
        case .back:
            return VolumeLandmarks(mev: 10, mavUpper: 20, highUpper: 25)
        case .quads:
            return VolumeLandmarks(mev: 8, mavUpper: 18, highUpper: 22)
        case .hamstrings:
            return VolumeLandmarks(mev: 6, mavUpper: 14, highUpper: 18)
        case .glutes:
            return VolumeLandmarks(mev: 6, mavUpper: 16, highUpper: 20)
        case .shoulders:
            return VolumeLandmarks(mev: 8, mavUpper: 18, highUpper: 22)
        case .biceps:
            return VolumeLandmarks(mev: 6, mavUpper: 16, highUpper: 20)
        case .triceps:
            return VolumeLandmarks(mev: 6, mavUpper: 14, highUpper: 18)
        case .calves:
            return VolumeLandmarks(mev: 6, mavUpper: 14, highUpper: 18)
        case .core:
            return VolumeLandmarks(mev: 6, mavUpper: 14, highUpper: 18)
        }
    }

    var baseRecoveryHours: Double {
        switch self {
        case .quads, .hamstrings, .back, .glutes, .chest:
            return 48.0
        case .shoulders, .biceps, .triceps, .calves, .core:
            return 36.0
        }
    }
}

struct VolumeLandmarks: Equatable, Sendable {
    /// First productive set count (MEV).
    var mev: Double
    /// Inclusive top of the MAV / productive band.
    var mavUpper: Double
    /// Inclusive top of the high band (MRV).
    var highUpper: Double
}

enum VolumeZone: String, Equatable, Sendable {
    case belowMEV
    case productive
    case high
    case aboveMRV
}

enum VolumeWindowMode: String, Equatable, Sendable, CaseIterable {
    case rollingSevenDays
    case calendarWeek
}

enum MuscleRecoveryState: String, Equatable, Sendable {
    case recovered
    case recovering
    case fatigued
}

struct MuscleRecoveryStatus: Equatable, Sendable {
    var state: MuscleRecoveryState
    var summary: String
    var hoursSinceLastTrained: Double?
    var requiredHours: Double
    var remainingHours: Int
}

struct MuscleVolumeCard: Equatable, Sendable {
    var group: CanonicalMuscleGroup
    var effectiveSets: Double
    var zone: VolumeZone
    var landmarks: VolumeLandmarks
    var recovery: MuscleRecoveryStatus
}

struct MuscleVolumeRecoveryReport: Equatable, Sendable {
    var window: VolumeWindowMode
    var windowStart: Date
    var windowEnd: Date
    var cards: [MuscleVolumeCard]
    var disclaimer: String
}

// MARK: - Engine

enum MuscleVolumeRecoveryEngine {
    static let dropSetCap = 1.5
    static let dropSegmentCredit = 0.25

    static func report(
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        window: VolumeWindowMode,
        readiness: ReadinessScore?,
        now: Date,
        calendar: Calendar
    ) -> MuscleVolumeRecoveryReport {
        let bounds = windowBounds(window: window, now: now, calendar: calendar)
        var volume: [CanonicalMuscleGroup: Double] = [:]
        for group in CanonicalMuscleGroup.allCases {
            volume[group] = 0
        }

        let completed = sessions.filter(\.isCompleted)
        for session in completed {
            let stamp = session.endTime ?? session.startTime
            guard stamp >= bounds.start && stamp <= bounds.end else { continue }
            for log in session.exerciseLogs {
                let exercise = resolvedExercise(for: log, library: exercisesById)
                let credits = muscleCredits(for: exercise)
                guard !credits.isEmpty else { continue }
                for set in log.loggedSets where set.countsTowardVolumeTotals {
                    let hard = effectiveHardSets(for: set)
                    for (group, multiplier) in credits {
                        volume[group, default: 0] += hard * multiplier
                    }
                }
            }
        }

        let measured = (readiness?.isMeasured == true) ? readiness : nil
        let cards = CanonicalMuscleGroup.allCases.map { group in
            let sets = volume[group] ?? 0
            return MuscleVolumeCard(
                group: group,
                effectiveSets: sets,
                zone: zone(for: sets, landmarks: group.landmarks),
                landmarks: group.landmarks,
                recovery: recoveryStatus(
                    group: group,
                    sessions: completed,
                    exercisesById: exercisesById,
                    readiness: measured,
                    now: now
                )
            )
        }

        return MuscleVolumeRecoveryReport(
            window: window,
            windowStart: bounds.start,
            windowEnd: bounds.end,
            cards: cards,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
    }

    /// `1.0` hard set plus `0.25` per drop segment, capped at `1.5`.
    static func effectiveHardSets(for set: LoggedSet) -> Double {
        let extra = Double(set.dropSegments.count) * dropSegmentCredit
        return min(dropSetCap, 1.0 + extra)
    }

    /// Primary canonical group at `1.0x`; each distinct remaining canonical group at `0.5x`.
    static func muscleCredits(for exercise: Exercise) -> [(CanonicalMuscleGroup, Double)] {
        let mapped = exercise.targetedMuscles.compactMap(CanonicalMuscleGroup.canonical(for:))
        guard let primary = mapped.first else { return [] }
        var credits: [(CanonicalMuscleGroup, Double)] = [(primary, 1.0)]
        var seen: Set<CanonicalMuscleGroup> = [primary]
        for group in mapped.dropFirst() where seen.insert(group).inserted {
            credits.append((group, 0.5))
        }
        return credits
    }

    static func zone(for sets: Double, landmarks: VolumeLandmarks) -> VolumeZone {
        if sets < landmarks.mev { return .belowMEV }
        if sets <= landmarks.mavUpper { return .productive }
        if sets <= landmarks.highUpper { return .high }
        return .aboveMRV
    }

    static func windowBounds(
        window: VolumeWindowMode,
        now: Date,
        calendar: Calendar
    ) -> (start: Date, end: Date) {
        switch window {
        case .rollingSevenDays:
            let start = calendar.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 24 * 3600)
            return (start, now)
        case .calendarWeek:
            let startOfDay = calendar.startOfDay(for: now)
            let weekday = calendar.component(.weekday, from: startOfDay)
            // Gregorian: Sunday = 1 ... Saturday = 7. Monday-start offset:
            let daysFromMonday = (weekday + 5) % 7
            let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: startOfDay) ?? startOfDay
            let nextMonday = calendar.date(byAdding: .day, value: 7, to: monday) ?? monday.addingTimeInterval(7 * 24 * 3600)
            let sundayEnd = nextMonday.addingTimeInterval(-0.001)
            return (monday, sundayEnd)
        }
    }

    // MARK: Recovery

    static func recoveryStatus(
        group: CanonicalMuscleGroup,
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        readiness: ReadinessScore?,
        now: Date
    ) -> MuscleRecoveryStatus {
        let cutoff = now.addingTimeInterval(-14 * 24 * 3600)
        var latest: (end: Date, sets: Double, meanRPE: Double?)?

        let ordered = sessions.sorted { lhs, rhs in
            let leftEnd = lhs.endTime ?? lhs.startTime
            let rightEnd = rhs.endTime ?? rhs.startTime
            if leftEnd != rightEnd { return leftEnd > rightEnd }
            if lhs.startTime != rhs.startTime { return lhs.startTime > rhs.startTime }
            return lhs.id.uuidString > rhs.id.uuidString
        }
        for session in ordered {
            let end = session.endTime ?? session.startTime
            if end < cutoff { continue }
            if end > now { continue }
            let contribution = sessionContribution(
                session: session,
                group: group,
                exercisesById: exercisesById
            )
            if contribution.sets >= 1.0 {
                latest = (end, contribution.sets, contribution.meanRPE)
                break
            }
        }

        guard let latest else {
            return MuscleRecoveryStatus(
                state: .recovered,
                summary: "Recovered — ready to train",
                hoursSinceLastTrained: nil,
                requiredHours: group.baseRecoveryHours,
                remainingHours: 0
            )
        }

        let hours = max(0, now.timeIntervalSince(latest.end) / 3600.0)
        let required = requiredRecoveryHours(
            group: group,
            sessionSets: latest.sets,
            meanRPE: latest.meanRPE,
            readiness: readiness
        )
        if hours >= required {
            return MuscleRecoveryStatus(
                state: .recovered,
                summary: "Recovered — ready to train",
                hoursSinceLastTrained: hours,
                requiredHours: required,
                remainingHours: 0
            )
        }
        if hours >= required * 0.55 {
            let remaining = max(0, Int((required - hours).rounded()))
            return MuscleRecoveryStatus(
                state: .recovering,
                summary: "Recovering — ~\(remaining)h to full",
                hoursSinceLastTrained: hours,
                requiredHours: required,
                remainingHours: remaining
            )
        }
        return MuscleRecoveryStatus(
            state: .fatigued,
            summary: "Recently trained — \(Int(hours))h ago",
            hoursSinceLastTrained: hours,
            requiredHours: required,
            remainingHours: max(0, Int((required - hours).rounded()))
        )
    }

    static func requiredRecoveryHours(
        group: CanonicalMuscleGroup,
        sessionSets: Double,
        meanRPE: Double?,
        readiness: ReadinessScore?
    ) -> Double {
        let volumeMult: Double
        if sessionSets <= 4 {
            volumeMult = 0.85
        } else if sessionSets <= 8 {
            volumeMult = 1.0
        } else {
            volumeMult = 1.25
        }

        let rpeMult: Double
        if let meanRPE {
            if meanRPE >= 9.0 {
                rpeMult = 1.15
            } else if meanRPE <= 7.0 {
                rpeMult = 0.90
            } else {
                rpeMult = 1.0
            }
        } else {
            rpeMult = 1.0
        }

        let readinessMult: Double
        if let readiness, readiness.isMeasured {
            switch readiness.band {
            case .low:
                readinessMult = 1.20
            case .moderate:
                readinessMult = 1.05
            case .good, .optimal:
                readinessMult = 1.0
            }
        } else {
            readinessMult = 1.0
        }

        let raw = group.baseRecoveryHours * volumeMult * rpeMult * readinessMult
        return min(96.0, max(24.0, raw))
    }

    // MARK: Private

    private static func resolvedExercise(
        for log: ExerciseLog,
        library: [UUID: Exercise]
    ) -> Exercise {
        if let id = log.workoutExercise.exerciseId, let exercise = library[id] {
            return exercise
        }
        let name = log.workoutExercise.snapshot?.nameAtTimeOfLog ?? log.workoutExercise.slotLabel
        if let named = exerciseMatchingName(name, library: library) {
            return named
        }
        return Exercise(
            id: log.workoutExercise.exerciseId ?? log.id,
            name: name,
            description: "",
            targetedMuscles: [],
            isCustom: true
        )
    }

    /// Case-insensitive name match against the provided library, then the bundled strength seed.
    private static func exerciseMatchingName(
        _ rawName: String,
        library: [UUID: Exercise]
    ) -> Exercise? {
        let key = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }

        let libraryMatches = library.values
            .filter { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        if let usable = libraryMatches.first(where: hasUsableMuscles) {
            return usable
        }

        let seedMatch = StrengthExerciseSeed.allExercises().first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }
        if let seedMatch, hasUsableMuscles(seedMatch) {
            return seedMatch
        }

        return libraryMatches.first ?? seedMatch
    }

    private static func hasUsableMuscles(_ exercise: Exercise) -> Bool {
        exercise.targetedMuscles.contains { CanonicalMuscleGroup.canonical(for: $0) != nil }
    }

    private static func sessionContribution(
        session: WorkoutSession,
        group: CanonicalMuscleGroup,
        exercisesById: [UUID: Exercise]
    ) -> (sets: Double, meanRPE: Double?) {
        var sets = 0.0
        var rpes: [Double] = []
        for log in session.exerciseLogs {
            let exercise = resolvedExercise(for: log, library: exercisesById)
            let credits = muscleCredits(for: exercise)
            guard let multiplier = credits.first(where: { $0.0 == group })?.1 else { continue }
            for set in log.loggedSets where set.countsTowardVolumeTotals {
                sets += effectiveHardSets(for: set) * multiplier
                if let rpe = set.rpe {
                    rpes.append(rpe)
                }
            }
        }
        let mean: Double? = rpes.isEmpty ? nil : rpes.reduce(0, +) / Double(rpes.count)
        return (sets, mean)
    }
}
