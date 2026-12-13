//
//  FitLogIntentBridge.swift
//  FitLog
//
//  Queues Siri / Shortcuts intent actions for the main app to consume on launch.
//

import Foundation

enum FitLogIntentBridge {
    private enum Key {
        static let pendingLogSet = "fitlog.intent.pendingLogSet"
        static let pendingStartWorkoutName = "fitlog.intent.pendingStartWorkoutName"
        static let pendingRestTimerSeconds = "fitlog.intent.pendingRestTimerSeconds"
        static let pendingUseThisExerciseLastTimedRestTime = "fitlog.intent.pendingUseThisExerciseLastTimedRestTime"
        static let exerciseLibrarySnapshot = "fitlog.intent.exerciseLibrarySnapshot"
        static let wulfeniteSessionSnapshot = "fitlog.intent.wulfeniteSessionSnapshot"
        static let wulfeniteRestEndsAt = "fitlog.intent.wulfeniteRestEndsAt"
    }

    struct PendingLogSet: Codable, Equatable {
        var exerciseId: UUID?
        var weight: Double
        var reps: Int
        var rpe: Double?
    }

    struct ExerciseSnapshotEntry: Codable, Equatable {
        var id: UUID
        var name: String
    }

    /// In-progress snapshot for Wulfenite Siri use-this-exercise-last-timed-rest /
    /// this-exercise-last-timed-rest / this-exercise-timed-sets-logged.
    /// Distinct from mimetiteSessionSnapshot, pyromorphiteSessionSnapshot,
    /// vanadiniteSessionSnapshot, apatiteSessionSnapshot,
    /// borniteSessionSnapshot, chalcopyriteSessionSnapshot,
    /// marcasiteSessionSnapshot, pyriteSessionSnapshot,
    /// clinozoisiteSessionSnapshot, allaniteSessionSnapshot,
    /// epidoteSessionSnapshot, zoisiteSessionSnapshot,
    /// andalusiteSessionSnapshot, spheneSessionSnapshot,
    /// hiddeniteSessionSnapshot, kunziteSessionSnapshot,
    /// morganiteSessionSnapshot, berylSessionSnapshot,
    /// kyaniteSessionSnapshot, ioliteSessionSnapshot,
    /// azuriteSessionSnapshot, malachiteSessionSnapshot,
    /// hematiteSessionSnapshot, sunstoneSessionSnapshot,
    /// larimarSessionSnapshot, turquoiseSessionSnapshot,
    /// coralSessionSnapshot, amberSessionSnapshot, jadeSessionSnapshot,
    /// fluoriteSessionSnapshot, obsidianSessionSnapshot,
    /// zirconSessionSnapshot, spinelSessionSnapshot,
    /// alexandriteSessionSnapshot, moonstoneSessionSnapshot,
    /// tanzaniteSessionSnapshot, aquamarineSessionSnapshot,
    /// tourmalineSessionSnapshot, jasperSessionSnapshot,
    /// lapisHistorySnapshot, peridotFinishSnapshot, onyxNextPlanSnapshot,
    /// garnetLibrarySnapshot, amethystTomorrowSnapshot,
    /// emeraldStrengthSnapshot, sapphireTodaySnapshot, rubyRepeatSnapshot,
    /// citrineLastLoadSnapshot, and topaz LastSavedWorkoutSnapshot.
    struct WulfeniteSessionSnapshot: Codable, Equatable {
        var inProgressWorkoutName: String?
        var focusedExerciseName: String?
        var focusedIsIncomplete: Bool
        var focusedIsPlaceholder: Bool
        var lastTimedRestSeconds: Int?
        var lastTimedRestExerciseName: String?
        var timedSetsLogged: Int
        var canUseLastTimedRest: Bool
        var restEndsAtEpoch: TimeInterval?
        var hasOpenPlaceholder: Bool
        var isReadyToFinish: Bool

        init(
            inProgressWorkoutName: String? = nil,
            focusedExerciseName: String? = nil,
            focusedIsIncomplete: Bool = false,
            focusedIsPlaceholder: Bool = false,
            lastTimedRestSeconds: Int? = nil,
            lastTimedRestExerciseName: String? = nil,
            timedSetsLogged: Int = 0,
            canUseLastTimedRest: Bool = false,
            restEndsAtEpoch: TimeInterval? = nil,
            hasOpenPlaceholder: Bool = false,
            isReadyToFinish: Bool = false
        ) {
            self.inProgressWorkoutName = inProgressWorkoutName
            self.focusedExerciseName = focusedExerciseName
            self.focusedIsIncomplete = focusedIsIncomplete
            self.focusedIsPlaceholder = focusedIsPlaceholder
            self.lastTimedRestSeconds = lastTimedRestSeconds
            self.lastTimedRestExerciseName = lastTimedRestExerciseName
            self.timedSetsLogged = timedSetsLogged
            self.canUseLastTimedRest = canUseLastTimedRest
            self.restEndsAtEpoch = restEndsAtEpoch
            self.hasOpenPlaceholder = hasOpenPlaceholder
            self.isReadyToFinish = isReadyToFinish
        }
    }

    private static var defaults: UserDefaults { .standard }

    // MARK: - Queue (called from App Intents)

    static func queueLogSet(_ payload: PendingLogSet) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        defaults.set(data, forKey: Key.pendingLogSet)
    }

    static func queueStartWorkout(named name: String?) {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            defaults.set(name, forKey: Key.pendingStartWorkoutName)
        } else {
            defaults.set("", forKey: Key.pendingStartWorkoutName)
        }
    }

    static func queueRestTimer(seconds: Int) {
        defaults.set(seconds, forKey: Key.pendingRestTimerSeconds)
    }

    static func queueUseThisExerciseLastTimedRestTime() {
        defaults.set(true, forKey: Key.pendingUseThisExerciseLastTimedRestTime)
    }

    static func publishWulfeniteRestEndsAt(_ date: Date?) {
        if let date, WulfeniteAskFitLog.remainingRestSeconds(restEndsAt: date) != nil {
            defaults.set(date.timeIntervalSince1970, forKey: Key.wulfeniteRestEndsAt)
        } else {
            defaults.removeObject(forKey: Key.wulfeniteRestEndsAt)
        }
    }

    static func loadWulfeniteRestEndsAt() -> Date? {
        guard let epoch = defaults.object(forKey: Key.wulfeniteRestEndsAt) as? Double else {
            return nil
        }
        return Date(timeIntervalSince1970: epoch)
    }

    static func publishWulfeniteSessionSnapshot(_ snapshot: WulfeniteSessionSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Key.wulfeniteSessionSnapshot)
    }

    static func loadWulfeniteSessionSnapshot() -> WulfeniteSessionSnapshot? {
        guard
            let data = defaults.data(forKey: Key.wulfeniteSessionSnapshot),
            let snapshot = try? JSONDecoder().decode(WulfeniteSessionSnapshot.self, from: data)
        else { return nil }
        return snapshot
    }

    static func publishExerciseLibrary(_ exercises: [ExerciseSnapshotEntry]) {
        guard let data = try? JSONEncoder().encode(exercises) else { return }
        defaults.set(data, forKey: Key.exerciseLibrarySnapshot)
    }

    static func loadExerciseLibrary() -> [ExerciseSnapshotEntry] {
        guard
            let data = defaults.data(forKey: Key.exerciseLibrarySnapshot),
            let entries = try? JSONDecoder().decode([ExerciseSnapshotEntry].self, from: data)
        else { return [] }
        return entries
    }

    // MARK: - Consume (called from main app)

    static func consumePendingLogSet() -> PendingLogSet? {
        guard
            let data = defaults.data(forKey: Key.pendingLogSet),
            let payload = try? JSONDecoder().decode(PendingLogSet.self, from: data)
        else { return nil }
        defaults.removeObject(forKey: Key.pendingLogSet)
        return payload
    }

    static func consumePendingStartWorkoutName() -> String? {
        guard defaults.object(forKey: Key.pendingStartWorkoutName) != nil else { return nil }
        let raw = defaults.string(forKey: Key.pendingStartWorkoutName) ?? ""
        defaults.removeObject(forKey: Key.pendingStartWorkoutName)
        return raw
    }

    static func consumePendingRestTimerSeconds() -> Int? {
        guard let value = defaults.object(forKey: Key.pendingRestTimerSeconds) as? Int else { return nil }
        defaults.removeObject(forKey: Key.pendingRestTimerSeconds)
        return value
    }

    static func consumePendingUseThisExerciseLastTimedRestTime() -> Bool {
        guard defaults.object(forKey: Key.pendingUseThisExerciseLastTimedRestTime) != nil else { return false }
        let queued = defaults.bool(forKey: Key.pendingUseThisExerciseLastTimedRestTime)
        defaults.removeObject(forKey: Key.pendingUseThisExerciseLastTimedRestTime)
        return queued
    }
}
