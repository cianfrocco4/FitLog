//
//  MuscleRecoveryGuardrailEngine.swift
//  FitLog
//
//  Pure advisory wrapper around MuscleVolumeRecoveryEngine. Does not duplicate
//  recovery-decay math and never persists recovery state.
//

import Foundation

enum MuscleRecoveryGuardrailEngine {
    static let primaryWeight = 1.0
    static let secondaryWeight = 0.5

    /// Live advisory for `workout` on `targetDate`. Always `isBlocking == false`.
    static func evaluate(
        workout: Workout,
        targetDate: Date,
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        candidateWorkouts: [Workout] = [],
        readiness: ReadinessScore? = nil,
        now: Date,
        calendar: Calendar
    ) -> MuscleRecoveryGuardrailReport {
        let evaluationNow = evaluationInstant(targetDate: targetDate, now: now, calendar: calendar)
        let recoveryReport = MuscleVolumeRecoveryEngine.report(
            sessions: sessions,
            exercisesById: exercisesById,
            window: .rollingSevenDays,
            readiness: readiness,
            now: evaluationNow,
            calendar: calendar
        )
        let cardsByGroup = Dictionary(uniqueKeysWithValues: recoveryReport.cards.map { ($0.group, $0) })
        let roles = muscleRoles(for: workout, exercisesById: exercisesById)

        if roles.isConditioningOnly {
            return clearReport(
                workout: workout,
                targetDate: targetDate,
                headline: "\(workout.name) is conditioning work, so strength-recovery guardrails stay quiet.",
                why: "This template has no primary strength muscles to recover.",
                options: ["Start the session when you are ready."]
            )
        }

        let affected = affectedMuscles(roles: roles, cardsByGroup: cardsByGroup)
        let previousDayMuscles = primaryMusclesTrained(
            onDayBefore: targetDate,
            sessions: sessions,
            exercisesById: exercisesById,
            calendar: calendar
        )
        let severity = severity(
            affected: affected,
            previousDayPrimaryMuscles: previousDayMuscles
        )
        let alternative = suggestedAlternative(
            current: workout,
            currentSeverity: severity,
            candidates: candidateWorkouts,
            cardsByGroup: cardsByGroup,
            exercisesById: exercisesById,
            previousDayPrimaryMuscles: previousDayMuscles
        )
        let copy = coachingCopy(
            workout: workout,
            severity: severity,
            affected: affected,
            alternative: alternative
        )

        return MuscleRecoveryGuardrailReport(
            severity: severity,
            isBlocking: false,
            isAdvisoryOnly: true,
            targetDate: targetDate,
            workoutId: workout.id,
            workoutName: workout.name,
            affectedMuscles: affected,
            headline: copy.headline,
            why: copy.why,
            options: copy.options,
            suggestedAlternative: alternative
        )
    }

    /// Freshness in `0...100`. Higher is more recovered for this template's muscles.
    static func freshnessScore(
        for workout: Workout,
        cardsByGroup: [CanonicalMuscleGroup: MuscleVolumeCard],
        exercisesById: [UUID: Exercise]
    ) -> Double {
        let roles = muscleRoles(for: workout, exercisesById: exercisesById)
        if roles.isConditioningOnly { return 100 }
        var weighted = 0.0
        var weightSum = 0.0
        for group in CanonicalMuscleGroup.allCases {
            let weight: Double
            if roles.primary.contains(group) {
                weight = primaryWeight
            } else if roles.secondary.contains(group) {
                weight = secondaryWeight
            } else {
                continue
            }
            let card = cardsByGroup[group]
            weighted += recoveryPercent(from: card?.recovery) * weight
            weightSum += weight
        }
        guard weightSum > 0 else { return 100 }
        return weighted / weightSum
    }

    static func recoveryPercent(from status: MuscleRecoveryStatus?) -> Double {
        guard let status else { return 100 }
        if status.state == .recovered { return 100 }
        guard status.requiredHours > 0 else { return 100 }
        guard let hours = status.hoursSinceLastTrained else { return 100 }
        return min(100, max(0, (hours / status.requiredHours) * 100))
    }

    static func muscleRoles(
        for workout: Workout,
        exercisesById: [UUID: Exercise]
    ) -> (primary: Set<CanonicalMuscleGroup>, secondary: Set<CanonicalMuscleGroup>, isConditioningOnly: Bool) {
        if workout.workoutKind == .cardio {
            return ([], [], true)
        }

        var primary: Set<CanonicalMuscleGroup> = []
        var secondary: Set<CanonicalMuscleGroup> = []
        var sawStrengthMuscles = false

        for row in workout.exercises {
            if isCardioRow(row, exercisesById: exercisesById) { continue }
            let credits = credits(for: row, exercisesById: exercisesById)
            guard !credits.isEmpty else { continue }
            sawStrengthMuscles = true
            for (index, credit) in credits.enumerated() {
                if index == 0 {
                    primary.insert(credit.0)
                } else {
                    secondary.insert(credit.0)
                }
            }
        }

        secondary.subtract(primary)
        let conditioningOnly = !sawStrengthMuscles
        return (primary, secondary, conditioningOnly)
    }

    // MARK: - Internals

    static func evaluationInstant(targetDate: Date, now: Date, calendar: Calendar) -> Date {
        let targetStart = calendar.startOfDay(for: targetDate)
        let todayStart = calendar.startOfDay(for: now)
        if targetStart > todayStart {
            let time = calendar.dateComponents([.hour, .minute, .second], from: now)
            return calendar.date(
                bySettingHour: time.hour ?? 0,
                minute: time.minute ?? 0,
                second: time.second ?? 0,
                of: targetStart,
                matchingPolicy: .nextTime,
                repeatedTimePolicy: .first,
                direction: .forward
            ) ?? targetStart
        }
        return now
    }

    private static func affectedMuscles(
        roles: (primary: Set<CanonicalMuscleGroup>, secondary: Set<CanonicalMuscleGroup>, isConditioningOnly: Bool),
        cardsByGroup: [CanonicalMuscleGroup: MuscleVolumeCard]
    ) -> [MuscleRecoveryGuardrailMuscle] {
        CanonicalMuscleGroup.allCases.compactMap { group in
            let role: MuscleRecoveryGuardrailRole
            if roles.primary.contains(group) {
                role = .primary
            } else if roles.secondary.contains(group) {
                role = .secondary
            } else {
                return nil
            }
            let status = cardsByGroup[group]?.recovery
            return MuscleRecoveryGuardrailMuscle(
                group: group,
                role: role,
                recoveryPercent: recoveryPercent(from: status),
                remainingHours: status?.remainingHours ?? 0,
                hoursSinceLastTrained: status?.hoursSinceLastTrained,
                state: status?.state ?? .recovered
            )
        }
    }

    private static func severity(
        affected: [MuscleRecoveryGuardrailMuscle],
        previousDayPrimaryMuscles: Set<CanonicalMuscleGroup>
    ) -> MuscleRecoveryGuardrailSeverity {
        let primaryFatigued = affected.contains { $0.role == .primary && $0.state == .fatigued }
        let primaryRecovering = affected.contains { $0.role == .primary && $0.state == .recovering }
        let secondaryFatigued = affected.contains { $0.role == .secondary && $0.state == .fatigued }
        let stackedPrimary = affected.contains {
            $0.role == .primary
                && $0.state != .recovered
                && previousDayPrimaryMuscles.contains($0.group)
        }

        if primaryFatigued {
            return .highFatigue
        }
        if stackedPrimary {
            return .recoveryConflict
        }
        if primaryRecovering || secondaryFatigued {
            return .caution
        }
        return .clear
    }

    private static func suggestedAlternative(
        current: Workout,
        currentSeverity: MuscleRecoveryGuardrailSeverity,
        candidates: [Workout],
        cardsByGroup: [CanonicalMuscleGroup: MuscleVolumeCard],
        exercisesById: [UUID: Exercise],
        previousDayPrimaryMuscles: Set<CanonicalMuscleGroup>
    ) -> MuscleRecoveryGuardrailAlternative? {
        guard currentSeverity != .clear else { return nil }
        let currentScore = freshnessScore(
            for: current,
            cardsByGroup: cardsByGroup,
            exercisesById: exercisesById
        )

        let ranked = candidates
            .filter { candidate in
                guard candidate.id != current.id else { return false }
                return !muscleRoles(for: candidate, exercisesById: exercisesById).isConditioningOnly
            }
            .map { candidate -> MuscleRecoveryGuardrailAlternative in
                let score = freshnessScore(
                    for: candidate,
                    cardsByGroup: cardsByGroup,
                    exercisesById: exercisesById
                )
                let roles = muscleRoles(for: candidate, exercisesById: exercisesById)
                let affected = affectedMuscles(roles: roles, cardsByGroup: cardsByGroup)
                let candidateSeverity = severity(
                    affected: affected,
                    previousDayPrimaryMuscles: previousDayPrimaryMuscles
                )
                return MuscleRecoveryGuardrailAlternative(
                    workoutId: candidate.id,
                    workoutName: candidate.name,
                    freshnessScore: score,
                    severity: candidateSeverity
                )
            }
            .filter { $0.freshnessScore > currentScore + 0.5 }
            .filter { $0.severity == .clear || $0.severity == .caution }
            .sorted { lhs, rhs in
                if lhs.severity != rhs.severity {
                    return severityRank(lhs.severity) < severityRank(rhs.severity)
                }
                if lhs.freshnessScore != rhs.freshnessScore {
                    return lhs.freshnessScore > rhs.freshnessScore
                }
                if lhs.workoutName != rhs.workoutName {
                    return lhs.workoutName < rhs.workoutName
                }
                return lhs.workoutId.uuidString < rhs.workoutId.uuidString
            }

        return ranked.first
    }

    private static func severityRank(_ severity: MuscleRecoveryGuardrailSeverity) -> Int {
        switch severity {
        case .clear: return 0
        case .caution: return 1
        case .recoveryConflict: return 2
        case .highFatigue: return 3
        }
    }

    private static func coachingCopy(
        workout: Workout,
        severity: MuscleRecoveryGuardrailSeverity,
        affected: [MuscleRecoveryGuardrailMuscle],
        alternative: MuscleRecoveryGuardrailAlternative?
    ) -> (headline: String, why: String, options: [String]) {
        let stressed = affected.filter { $0.state != .recovered }
        let names = stressed.map(\.group.displayName)
        let nameList = list(names)
        let hoursBits = stressed.prefix(3).map { muscle in
            if muscle.remainingHours > 0 {
                return "\(muscle.group.displayName) ~\(muscle.remainingHours)h remaining (\(Int(muscle.recoveryPercent.rounded()))% recovered)"
            }
            return "\(muscle.group.displayName) \(Int(muscle.recoveryPercent.rounded()))% recovered"
        }
        let hoursText = hoursBits.joined(separator: "; ")

        switch severity {
        case .clear:
            return (
                "\(workout.name) looks ready to train.",
                "Target muscles are recovered enough for this session.",
                ["Start the session as planned."]
            )
        case .caution:
            var options = [
                "Proceed anyway if you feel good.",
                "Trim volume: drop 1 set on the recovering muscles.",
            ]
            if let alternative {
                options.append("Swap to \(alternative.workoutName), which is fresher today.")
            } else {
                options.append("Reschedule to a later day if you want more recovery.")
            }
            return (
                "\(workout.name) is trainable, with a few muscles still recovering.",
                hoursText.isEmpty
                    ? "\(nameList) still recovering from recent work."
                    : "Recent work is still landing on \(nameList). \(hoursText).",
                options
            )
        case .highFatigue:
            var options = [
                "Proceed anyway; this is a suggestion, not a lock.",
                "Trim volume: drop 1 set on the fatigued muscles.",
            ]
            if let alternative {
                options.append("Swap to \(alternative.workoutName) or reschedule this session.")
            } else {
                options.append("Reschedule to a fresher day if you want an easier session.")
            }
            return (
                "\(workout.name) targets muscles that were trained heavily and are still fatigued.",
                hoursText.isEmpty
                    ? "\(nameList) need more recovery time."
                    : "\(nameList) were loaded recently. \(hoursText).",
                options
            )
        case .recoveryConflict:
            var options = [
                "Proceed anyway if you want to keep the original day.",
                "Trim volume: drop 1 set on the overlapping muscles.",
            ]
            if let alternative {
                options.append("Swap to \(alternative.workoutName) so those muscles get another day.")
            } else {
                options.append("Reschedule so the same muscles are not stacked on back-to-back days.")
            }
            return (
                "\(workout.name) repeats muscles that were trained yesterday.",
                hoursText.isEmpty
                    ? "\(nameList) overlap with yesterday's session."
                    : "Back-to-back work on \(nameList). \(hoursText).",
                options
            )
        }
    }

    private static func clearReport(
        workout: Workout,
        targetDate: Date,
        headline: String,
        why: String,
        options: [String]
    ) -> MuscleRecoveryGuardrailReport {
        MuscleRecoveryGuardrailReport(
            severity: .clear,
            isBlocking: false,
            isAdvisoryOnly: true,
            targetDate: targetDate,
            workoutId: workout.id,
            workoutName: workout.name,
            affectedMuscles: [],
            headline: headline,
            why: why,
            options: options,
            suggestedAlternative: nil
        )
    }

    private static func credits(
        for row: WorkoutExercise,
        exercisesById: [UUID: Exercise]
    ) -> [(CanonicalMuscleGroup, Double)] {
        if let exercise = resolvedExercise(for: row, exercisesById: exercisesById) {
            let credits = MuscleVolumeRecoveryEngine.muscleCredits(for: exercise)
            if !credits.isEmpty { return credits }
        }
        if let blueprint = row.slotBlueprint {
            return MuscleVolumeRecoveryEngine.muscleCredits(
                for: Exercise(
                    id: blueprint.defaultExerciseId ?? blueprint.id,
                    name: blueprint.label,
                    description: "",
                    targetedMuscles: blueprint.targetedMuscles
                )
            )
        }
        return []
    }

    private static func resolvedExercise(
        for row: WorkoutExercise,
        exercisesById: [UUID: Exercise]
    ) -> Exercise? {
        if let id = row.exerciseId, let exercise = exercisesById[id] {
            return exercise
        }
        let name = row.snapshot?.nameAtTimeOfLog ?? row.slotLabel
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return exercisesById.values
            .filter { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .first
    }

    private static func isCardioRow(_ row: WorkoutExercise, exercisesById: [UUID: Exercise]) -> Bool {
        if row.effectiveCardioPrescription != nil { return true }
        guard let exercise = resolvedExercise(for: row, exercisesById: exercisesById) else { return false }
        return exercise.modality == .cardio
    }

    private static func primaryMusclesTrained(
        onDayBefore targetDate: Date,
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        calendar: Calendar
    ) -> Set<CanonicalMuscleGroup> {
        guard let previous = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: targetDate)) else {
            return []
        }
        var groups: Set<CanonicalMuscleGroup> = []
        for session in sessions where session.isCompleted {
            let stamp = session.endTime ?? session.startTime
            guard calendar.isDate(stamp, inSameDayAs: previous) else { continue }
            let roles = muscleRoles(for: session.workout, exercisesById: exercisesById)
            groups.formUnion(roles.primary)
            if roles.primary.isEmpty {
                for log in session.exerciseLogs {
                    let exercise = resolvedExercise(for: log.workoutExercise, exercisesById: exercisesById)
                        ?? Exercise(
                            id: log.workoutExercise.exerciseId ?? log.id,
                            name: log.workoutExercise.snapshot?.nameAtTimeOfLog ?? log.workoutExercise.slotLabel,
                            description: "",
                            targetedMuscles: [],
                            isCustom: true
                        )
                    if let primary = MuscleVolumeRecoveryEngine.muscleCredits(for: exercise).first?.0 {
                        groups.insert(primary)
                    }
                }
            }
        }
        return groups
    }

    private static func list(_ names: [String]) -> String {
        switch names.count {
        case 0:
            return "Target muscles"
        case 1:
            return names[0]
        case 2:
            return "\(names[0]) and \(names[1])"
        default:
            let head = names.dropLast().joined(separator: ", ")
            return "\(head), and \(names[names.count - 1])"
        }
    }
}
