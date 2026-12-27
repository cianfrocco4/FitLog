//
//  SessionWinHeroPresentation.swift
//  FitLog
//
//  Session Win Hero presentation: volume delta vs the previous comparable
//  session, PR callouts (including unilateral L/R), progression wins,
//  muscle-stimulus recap, and the next scheduled workout.
//

import Foundation

struct SessionWinVolumeDelta: Equatable, Sendable {
    enum Direction: Equatable, Sendable {
        case up
        case down
        case flat
        case firstSession
    }

    var currentVolumePounds: Double
    var previousVolumePounds: Double?
    var comparableSessionName: String?
    var direction: Direction

    var deltaPounds: Double? {
        guard let previousVolumePounds else { return nil }
        return currentVolumePounds - previousVolumePounds
    }
}

struct SessionWinPRCallout: Equatable, Identifiable, Sendable {
    var id: String
    var exerciseName: String
    var title: String
    var side: ExerciseSide?
    var kind: PersonalRecordEvent.Kind

    var displayLine: String {
        if let side {
            return "\(exerciseName) · \(side.displayName) · \(title)"
        }
        return "\(exerciseName) · \(title)"
    }

    var accessibilityLabel: String {
        if let side {
            return "Personal record, \(exerciseName), \(side.displayName) side, \(title)"
        }
        return "Personal record, \(exerciseName), \(title)"
    }
}

struct SessionWinProgressionWin: Equatable, Identifiable, Sendable {
    var id: String
    var exerciseName: String
    var previousWeightPounds: Double
    var previousReps: Int
    var currentWeightPounds: Double
    var currentReps: Int
    var side: ExerciseSide?

    func detail(unit: WeightDisplayUnit) -> String {
        let previousLoad = Self.formatLoad(previousWeightPounds, unit: unit)
        let currentLoad = Self.formatLoad(currentWeightPounds, unit: unit)
        let heavier = currentWeightPounds > previousWeightPounds + 0.0001
        if heavier && currentReps != previousReps {
            return "\(previousLoad)×\(previousReps) → \(currentLoad)×\(currentReps)"
        }
        if heavier {
            return "\(previousLoad) → \(currentLoad)"
        }
        return "\(currentReps) reps, up from \(previousReps)"
    }

    func displayLine(unit: WeightDisplayUnit) -> String {
        if let side {
            return "\(exerciseName) · \(side.shortLabel) · \(detail(unit: unit))"
        }
        return "\(exerciseName) · \(detail(unit: unit))"
    }

    private static func formatLoad(_ pounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: pounds, unit: unit)
        return "\(WeightStoreConversion.formatDisplay(display)) \(unit.shortLabel)"
    }
}

struct SessionWinMuscleStimulus: Equatable, Identifiable, Sendable {
    var id: String { muscle.rawValue }
    var muscle: MuscleGroup
    var workingSets: Int
    var volumePounds: Double
}

struct SessionWinNextUp: Equatable, Sendable {
    var workoutName: String
    var date: Date
    var dayLabel: String
}

struct SessionWinScheduleDay: Equatable, Sendable {
    var date: Date
    var workoutName: String?
}

struct SessionWinHeroPresentation: Equatable, Sendable {
    var workoutName: String
    var durationFormatted: String
    var workingSetCount: Int
    var volume: SessionWinVolumeDelta
    var prCallouts: [SessionWinPRCallout]
    var progressionWins: [SessionWinProgressionWin]
    var muscleStimulus: [SessionWinMuscleStimulus]
    var nextUp: SessionWinNextUp?
    var isCardioOnly: Bool
    var skipCaption: String?

    var hasComparablePrior: Bool {
        volume.direction != .firstSession
    }

    func volumeDisplay(unit: WeightDisplayUnit) -> String {
        if isCardioOnly {
            return CardioMetricsCalculator.formatDuration(seconds: cardioDurationSeconds)
        }
        return WorkoutShareFormatting.volume(storedPounds: volume.currentVolumePounds, unit: unit)
    }

    func volumeCaption(unit: WeightDisplayUnit) -> String {
        if isCardioOnly {
            if cardioDistanceMeters > 0 {
                return CardioMetricsCalculator.formatDistance(meters: cardioDistanceMeters)
            }
            return "Cardio session"
        }
        return "Total volume"
    }

    func deltaCaption(unit: WeightDisplayUnit) -> String {
        let name = volume.comparableSessionName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lastLabel = name.isEmpty ? "last session" : "last \(name)"
        if volume.direction == .firstSession {
            let workout = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
            if workout.isEmpty {
                return "First session"
            }
            return "First \(workout)"
        }
        if isCardioOnly {
            return cardioDeltaCaption(lastLabel: lastLabel)
        }
        switch displayedDeltaDirection(unit: unit) {
        case .firstSession:
            return "First \(workoutName)"
        case .flat:
            return "Same volume as \(lastLabel)"
        case .up, .down:
            let delta = volume.deltaPounds ?? 0
            let display = WeightStoreConversion.displayValue(storedPounds: abs(delta), unit: unit)
            let formatted = String(format: "%.0f", display)
            let sign = displayedDeltaDirection(unit: unit) == .up ? "+" : "−"
            return "\(sign)\(formatted) \(unit.shortLabel) vs \(lastLabel)"
        }
    }

    func displayedDeltaDirection(unit: WeightDisplayUnit) -> SessionWinVolumeDelta.Direction {
        if volume.direction == .firstSession {
            return .firstSession
        }
        if isCardioOnly {
            let previous = previousCardioDurationSeconds ?? 0
            let delta = cardioDurationSeconds - previous
            if delta > 0 { return .up }
            if delta < 0 { return .down }
            return .flat
        }
        let delta = volume.deltaPounds ?? 0
        let display = WeightStoreConversion.displayValue(storedPounds: abs(delta), unit: unit)
        if String(format: "%.0f", display) == "0" {
            return .flat
        }
        return volume.direction
    }

    private func cardioDeltaCaption(lastLabel: String) -> String {
        switch displayedDeltaDirection(unit: .pounds) {
        case .firstSession:
            return "First \(workoutName)"
        case .flat:
            return "Same duration as \(lastLabel)"
        case .up, .down:
            let previous = previousCardioDurationSeconds ?? 0
            let delta = abs(cardioDurationSeconds - previous)
            let sign = displayedDeltaDirection(unit: .pounds) == .up ? "+" : "−"
            return "\(sign)\(CardioMetricsCalculator.formatDuration(seconds: delta)) vs \(lastLabel)"
        }
    }

    func muscleLine(_ row: SessionWinMuscleStimulus, unit: WeightDisplayUnit) -> String {
        let volume = WorkoutShareFormatting.volume(storedPounds: row.volumePounds, unit: unit)
        let sets = row.workingSets == 1 ? "1 set" : "\(row.workingSets) sets"
        return "\(sets) · \(volume)"
    }

    static func fallback(from summary: WorkoutCompletionSummary) -> SessionWinHeroPresentation {
        let isCardioOnly = summary.totalSets == 0 && summary.cardioSegmentCount > 0
        return SessionWinHeroPresentation(
            workoutName: summary.workoutName,
            durationFormatted: summary.durationFormatted,
            workingSetCount: summary.totalSets,
            volume: SessionWinVolumeDelta(
                currentVolumePounds: summary.totalVolumePounds,
                previousVolumePounds: nil,
                comparableSessionName: nil,
                direction: .firstSession
            ),
            prCallouts: summary.personalRecordHighlights.enumerated().map { index, line in
                SessionWinPRCallout(
                    id: "highlight-\(index)",
                    exerciseName: line,
                    title: "Personal record",
                    side: nil,
                    kind: .maxWeight
                )
            },
            progressionWins: [],
            muscleStimulus: [],
            nextUp: nil,
            isCardioOnly: isCardioOnly,
            cardioDurationSeconds: summary.totalCardioDurationSeconds,
            cardioDistanceMeters: summary.totalCardioDistanceMeters,
            previousCardioDurationSeconds: nil,
            skipCaption: nil
        )
    }
}

enum SessionWinHeroBuilder {
    static let nextUpLookaheadDays = 14
    static let progressionWinLimit = 6
    static let muscleRecapLimit = 8
    static let prCalloutLimit = 12

    static func make(
        session: WorkoutSession,
        summary: WorkoutCompletionSummary,
        completedSessions: [WorkoutSession],
        musclesForExerciseId: (UUID) -> [MuscleGroup],
        nextUp: SessionWinNextUp?,
        skipRecords: [ExerciseSkipRecord] = []
    ) -> SessionWinHeroPresentation {
        let isCardioOnly = summary.totalSets == 0 && summary.cardioSegmentCount > 0
        let prior = isCardioOnly
            ? previousComparableCardioSession(for: session, in: completedSessions)
            : previousComparableSession(for: session, in: completedSessions)
        let volume = volumeDelta(
            currentVolumePounds: summary.totalVolumePounds,
            currentSession: session,
            previous: prior
        )
        return SessionWinHeroPresentation(
            workoutName: summary.workoutName,
            durationFormatted: summary.durationFormatted,
            workingSetCount: summary.totalSets,
            volume: volume,
            prCallouts: prCallouts(in: session, completedSessions: completedSessions),
            progressionWins: progressionWins(current: session, previous: prior),
            muscleStimulus: muscleStimulus(
                in: session,
                musclesForExerciseId: musclesForExerciseId
            ),
            nextUp: nextUp,
            isCardioOnly: isCardioOnly,
            cardioDurationSeconds: summary.totalCardioDurationSeconds,
            cardioDistanceMeters: summary.totalCardioDistanceMeters,
            previousCardioDurationSeconds: prior.map(sessionCardioDurationSeconds),
            skipCaption: SessionSkipReasonCopy.sessionLine(session: session, records: skipRecords)
        )
    }

    static func sessionCardioDurationSeconds(_ session: WorkoutSession) -> Int {
        session.exerciseLogs
            .flatMap(\.loggedSets)
            .filter(\.countsTowardCardioTotals)
            .compactMap(\.cardioMetrics?.durationSec)
            .reduce(0, +)
    }

    /// Last completed session of the same library workout or workout name, excluding `session`.
    static func previousComparableSession(
        for session: WorkoutSession,
        in completedSessions: [WorkoutSession]
    ) -> WorkoutSession? {
        let currentName = normalizedName(session.workout.name)
        let currentLibraryId = session.sessionPlanOrigin?.libraryWorkoutId ?? session.workout.id
        let candidates = completedSessions.filter { other in
            guard other.id != session.id, other.isCompleted else { return false }
            let otherLibraryId = other.sessionPlanOrigin?.libraryWorkoutId ?? other.workout.id
            if otherLibraryId == currentLibraryId { return true }
            return normalizedName(other.workout.name) == currentName && !currentName.isEmpty
        }
        return candidates.max { lhs, rhs in
            (lhs.endTime ?? lhs.startTime) < (rhs.endTime ?? rhs.startTime)
        }
    }

    /// Last comparable session that actually logged cardio. Strength-only priors are ignored.
    static func previousComparableCardioSession(
        for session: WorkoutSession,
        in completedSessions: [WorkoutSession]
    ) -> WorkoutSession? {
        let currentName = normalizedName(session.workout.name)
        let currentLibraryId = session.sessionPlanOrigin?.libraryWorkoutId ?? session.workout.id
        let candidates = completedSessions.filter { other in
            guard other.id != session.id, other.isCompleted else { return false }
            guard sessionCardioDurationSeconds(other) > 0 else { return false }
            let otherLibraryId = other.sessionPlanOrigin?.libraryWorkoutId ?? other.workout.id
            if otherLibraryId == currentLibraryId { return true }
            return normalizedName(other.workout.name) == currentName && !currentName.isEmpty
        }
        return candidates.max { lhs, rhs in
            (lhs.endTime ?? lhs.startTime) < (rhs.endTime ?? rhs.startTime)
        }
    }

    static func volumeDelta(
        currentVolumePounds: Double,
        currentSession: WorkoutSession,
        previous: WorkoutSession?
    ) -> SessionWinVolumeDelta {
        guard let previous else {
            return SessionWinVolumeDelta(
                currentVolumePounds: currentVolumePounds,
                previousVolumePounds: nil,
                comparableSessionName: nil,
                direction: .firstSession
            )
        }
        let previousVolume = sessionVolumePounds(previous)
        let delta = currentVolumePounds - previousVolume
        let direction: SessionWinVolumeDelta.Direction
        if abs(delta) < 0.5 {
            direction = .flat
        } else if delta > 0 {
            direction = .up
        } else {
            direction = .down
        }
        let name = previous.workout.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return SessionWinVolumeDelta(
            currentVolumePounds: currentVolumePounds,
            previousVolumePounds: previousVolume,
            comparableSessionName: name.isEmpty ? currentSession.workout.name : name,
            direction: direction
        )
    }

    static func sessionVolumePounds(_ session: WorkoutSession) -> Double {
        session.exerciseLogs
            .flatMap(\.loggedSets)
            .filter(\.countsTowardVolumeTotals)
            .reduce(0.0) { $0 + max(0, $1.totalVolumeLoad) }
    }

    static func prCallouts(
        in session: WorkoutSession,
        completedSessions: [WorkoutSession]
    ) -> [SessionWinPRCallout] {
        var callouts: [SessionWinPRCallout] = []
        var seen = Set<String>()
        let history = completedSessions.filter { $0.id != session.id && $0.isCompleted }

        for log in session.exerciseLogs {
            guard !log.workoutExercise.isSlotPlaceholder, let exerciseId = log.workoutExercise.exerciseId else {
                continue
            }
            let name = exerciseName(for: log)
            let sortedSets = log.loggedSets.sorted { $0.timestamp < $1.timestamp }
            var priorBilateral = history
                .flatMap(\.exerciseLogs)
                .filter { $0.workoutExercise.exerciseId == exerciseId }
                .flatMap(\.loggedSets)

            for set in sortedSets {
                if set.unilateral != nil, set.countsTowardLoadPRMetrics, let entry = set.unilateral {
                    let priorSessions = UnilateralPersonalRecordDetector.priorSessions(
                        before: set,
                        log: log,
                        session: session,
                        completed: history
                    )
                    for side in ExerciseSide.allCases {
                        let kinds = UnilateralPersonalRecordDetector.kindsBeaten(
                            entry: entry,
                            side: side,
                            exerciseId: exerciseId,
                            priorSessions: priorSessions,
                            excludingSessionId: session.id
                        )
                        for kind in kinds {
                            let key = "\(exerciseId.uuidString)|\(side.rawValue)|\(kind.rawValue)"
                            guard seen.insert(key).inserted else { continue }
                            callouts.append(
                                SessionWinPRCallout(
                                    id: key,
                                    exerciseName: name,
                                    title: title(for: kind),
                                    side: side,
                                    kind: kind
                                )
                            )
                        }
                    }
                } else {
                    let events = PersonalRecordDetector.detect(
                        newSet: set,
                        priorSets: priorBilateral,
                        exerciseId: exerciseId,
                        exerciseName: name,
                        timestamp: set.timestamp
                    )
                    for event in events {
                        let key = "\(exerciseId.uuidString)|bilateral|\(event.kind.rawValue)"
                        guard seen.insert(key).inserted else { continue }
                        callouts.append(
                            SessionWinPRCallout(
                                id: key,
                                exerciseName: name,
                                title: event.title,
                                side: nil,
                                kind: event.kind
                            )
                        )
                    }
                }
                priorBilateral.append(set)
            }
        }
        return Array(callouts.prefix(prCalloutLimit))
    }

    static func progressionWins(
        current: WorkoutSession,
        previous: WorkoutSession?
    ) -> [SessionWinProgressionWin] {
        guard let previous else { return [] }
        var wins: [SessionWinProgressionWin] = []

        for log in current.exerciseLogs {
            guard !log.workoutExercise.isSlotPlaceholder, let exerciseId = log.workoutExercise.exerciseId else {
                continue
            }
            guard let priorLog = previous.exerciseLogs.first(where: { $0.workoutExercise.exerciseId == exerciseId }) else {
                continue
            }
            let name = exerciseName(for: log)
            let currentWorking = log.loggedSets.filter(\.countsTowardVolumeTotals)
            let priorWorking = priorLog.loggedSets.filter(\.countsTowardVolumeTotals)
            guard !currentWorking.isEmpty, !priorWorking.isEmpty else { continue }

            let currentUnilateral = currentWorking.contains { $0.unilateral != nil }
            let priorUnilateral = priorWorking.contains { $0.unilateral != nil }
            if currentUnilateral || priorUnilateral {
                for side in ExerciseSide.allCases {
                    guard let currentBest = bestSidePerformance(sets: currentWorking, side: side),
                          let priorBest = bestSidePerformance(sets: priorWorking, side: side)
                    else { continue }
                    if isProgression(current: currentBest, previous: priorBest) {
                        wins.append(
                            SessionWinProgressionWin(
                                id: "\(exerciseId.uuidString)|\(side.rawValue)",
                                exerciseName: name,
                                previousWeightPounds: priorBest.weight,
                                previousReps: priorBest.reps,
                                currentWeightPounds: currentBest.weight,
                                currentReps: currentBest.reps,
                                side: side
                            )
                        )
                    }
                }
            } else if let currentBest = bestBilateralPerformance(sets: currentWorking),
                      let priorBest = bestBilateralPerformance(sets: priorWorking),
                      isProgression(current: currentBest, previous: priorBest) {
                wins.append(
                    SessionWinProgressionWin(
                        id: exerciseId.uuidString,
                        exerciseName: name,
                        previousWeightPounds: priorBest.weight,
                        previousReps: priorBest.reps,
                        currentWeightPounds: currentBest.weight,
                        currentReps: currentBest.reps,
                        side: nil
                    )
                )
            }
        }
        return Array(wins.prefix(progressionWinLimit))
    }

    static func muscleStimulus(
        in session: WorkoutSession,
        musclesForExerciseId: (UUID) -> [MuscleGroup]
    ) -> [SessionWinMuscleStimulus] {
        var setsByMuscle: [MuscleGroup: Int] = [:]
        var volumeByMuscle: [MuscleGroup: Double] = [:]

        for log in session.exerciseLogs {
            guard !log.workoutExercise.isSlotPlaceholder else { continue }
            let working = log.loggedSets.filter(\.countsTowardVolumeTotals)
            guard !working.isEmpty else { continue }
            let volume = working.reduce(0.0) { $0 + max(0, $1.totalVolumeLoad) }
            let muscles: [MuscleGroup]
            if let exerciseId = log.workoutExercise.exerciseId {
                let resolved = musclesForExerciseId(exerciseId)
                muscles = resolved.isEmpty ? [.other] : resolved
            } else if let blueprint = log.workoutExercise.slotBlueprint, !blueprint.targetedMuscles.isEmpty {
                muscles = blueprint.targetedMuscles
            } else {
                muscles = [.other]
            }
            for muscle in muscles {
                setsByMuscle[muscle, default: 0] += working.count
                volumeByMuscle[muscle, default: 0] += volume
            }
        }

        return setsByMuscle.keys
            .map { muscle in
                SessionWinMuscleStimulus(
                    muscle: muscle,
                    workingSets: setsByMuscle[muscle] ?? 0,
                    volumePounds: volumeByMuscle[muscle] ?? 0
                )
            }
            .sorted { lhs, rhs in
                if lhs.volumePounds != rhs.volumePounds {
                    return lhs.volumePounds > rhs.volumePounds
                }
                return lhs.muscle.rawValue < rhs.muscle.rawValue
            }
            .prefix(muscleRecapLimit)
            .map { $0 }
    }

    static func nextUp(
        from upcoming: [SessionWinScheduleDay],
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: Date = Date()
    ) -> SessionWinNextUp? {
        guard let match = upcoming.first(where: {
            let name = $0.workoutName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !name.isEmpty
        }) else {
            return nil
        }
        let name = match.workoutName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return SessionWinNextUp(
            workoutName: name,
            date: match.date,
            dayLabel: nextUpDayLabel(for: match.date, calendar: calendar, locale: locale, now: now)
        )
    }

    static func nextUpDayLabel(
        for date: Date,
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: Date = Date()
    ) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return "Today"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }

    // MARK: - Private helpers

    private static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func exerciseName(for log: ExerciseLog) -> String {
        let snapshot = log.workoutExercise.snapshot?.nameAtTimeOfLog
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !snapshot.isEmpty { return snapshot }
        let slot = log.workoutExercise.slotLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return slot.isEmpty ? "Exercise" : slot
    }

    private static func title(for kind: PersonalRecordEvent.Kind) -> String {
        PersonalRecordEvent(
            exerciseId: UUID(),
            exerciseName: "",
            kind: kind,
            newValue: 0,
            previousValue: nil
        ).title
    }

    private struct SetPerformance: Equatable {
        var weight: Double
        var reps: Int
    }

    private static func bestBilateralPerformance(sets: [LoggedSet]) -> SetPerformance? {
        let ranked = sets.filter(\.countsTowardVolumeTotals)
        guard let best = ranked.max(by: { lhs, rhs in
            if abs(lhs.weight - rhs.weight) > 0.0001 { return lhs.weight < rhs.weight }
            return lhs.reps < rhs.reps
        }) else { return nil }
        return SetPerformance(weight: best.weight, reps: best.reps)
    }

    private static func bestSidePerformance(sets: [LoggedSet], side: ExerciseSide) -> SetPerformance? {
        var best: SetPerformance?
        for set in sets {
            let weight: Double
            let reps: Int
            if let entry = set.unilateral {
                weight = entry.weight(for: side)
                reps = entry.reps(for: side)
            } else {
                weight = set.weight
                reps = set.reps
            }
            guard reps > 0 else { continue }
            if let current = best {
                if weight > current.weight + 0.0001 || (abs(weight - current.weight) <= 0.0001 && reps > current.reps) {
                    best = SetPerformance(weight: weight, reps: reps)
                }
            } else {
                best = SetPerformance(weight: weight, reps: reps)
            }
        }
        return best
    }

    private static func isProgression(current: SetPerformance, previous: SetPerformance) -> Bool {
        let heavier = current.weight > previous.weight + 0.0001
        let moreReps = abs(current.weight - previous.weight) <= 0.0001 && current.reps > previous.reps
        return heavier || moreReps
    }
}
