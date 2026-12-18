//
//  ReadinessDailyPlanOverlayStore.swift
//  FitLog
//
//  Reversible per-day display overlay. The stored library workout is never rewritten.
//

import Foundation
import Observation

struct ReadinessDailyPlanOverlay: Codable, Equatable, Sendable {
    var mode: ReadinessDailyPlanAdjustment.Mode
    var setMultiplier: Double
    var targetRPEDelta: Double
    var headline: String

    init(adjustment: ReadinessDailyPlanAdjustment) {
        mode = adjustment.mode
        setMultiplier = adjustment.setMultiplier
        targetRPEDelta = adjustment.targetRPEDelta
        headline = adjustment.headline
    }

    init(
        mode: ReadinessDailyPlanAdjustment.Mode,
        setMultiplier: Double,
        targetRPEDelta: Double,
        headline: String
    ) {
        self.mode = mode
        self.setMultiplier = min(1.0, setMultiplier)
        self.targetRPEDelta = targetRPEDelta
        self.headline = headline
    }
}

@MainActor
@Observable
final class ReadinessDailyPlanOverlayStore {
    static let shared = ReadinessDailyPlanOverlayStore()

    private static let storageKey = "FitLog.readinessDailyPlanOverlay.v1"

    private let defaults: UserDefaults
    private var overlaysByDay: [String: ReadinessDailyPlanOverlay]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        overlaysByDay = Self.load(defaults: defaults)
    }

    func overlay(for dayKey: String) -> ReadinessDailyPlanOverlay? {
        overlaysByDay[dayKey]
    }

    func isActive(dayKey: String) -> Bool {
        overlaysByDay[dayKey] != nil
    }

    func accept(_ adjustment: ReadinessDailyPlanAdjustment, dayKey: String) {
        guard adjustment.mode != .insufficientData else { return }
        guard adjustment.setMultiplier < 0.999 || adjustment.targetRPEDelta != 0 || adjustment.mode == .recoveryDay else {
            return
        }
        overlaysByDay[dayKey] = ReadinessDailyPlanOverlay(adjustment: adjustment)
        persist()
    }

    /// Explicit "make lighter" acceptance: half the displayed sets, without marking rest.
    func acceptHalfVolume(dayKey: String) {
        overlaysByDay[dayKey] = ReadinessDailyPlanOverlay(
            mode: .lighterVolume,
            setMultiplier: 0.5,
            targetRPEDelta: -2,
            headline: "Lighter volume today."
        )
        persist()
    }

    func revert(dayKey: String) {
        guard overlaysByDay.removeValue(forKey: dayKey) != nil else { return }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(overlaysByDay) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private static func load(defaults: UserDefaults) -> [String: ReadinessDailyPlanOverlay] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: ReadinessDailyPlanOverlay].self, from: data)
        else { return [:] }
        return decoded
    }
}

enum ReadinessDailyPlanTargets {
    /// Displayed working-set count when today's overlay applies to this session.
    /// Cardio prescriptions keep their stored set count. `appliesToSession` is false for a workout that is not today's planned session.
    @MainActor
    static func displayedSetCount(planned: Int, isCardio: Bool, appliesToSession: Bool, dayKey: String? = nil) -> Int {
        guard appliesToSession, !isCardio, planned > 0 else { return planned }
        let key = dayKey ?? TrainingProgramState.dayKey(for: Date())
        guard let overlay = ReadinessDailyPlanOverlayStore.shared.overlay(for: key) else { return planned }
        guard overlay.setMultiplier < 0.999 else { return planned }
        return ReadinessDailyPlanAdjustment.adjustedSetCount(plannedSets: planned, multiplier: overlay.setMultiplier)
    }

    /// True when the in-progress session is the workout today's plan adjustment was accepted for.
    static func appliesToSession(origin: WorkoutPlanRef?, plannedWorkoutID: UUID?) -> Bool {
        guard let origin, let plannedWorkoutID else { return false }
        return origin.libraryWorkoutId == plannedWorkoutID
    }

    @MainActor
    static func plannedWorkoutID(dataVM: DataManager, on date: Date = Date()) -> UUID? {
        guard case .workout(let ref) = dataVM.resolvedScheduleDay(for: date) else { return nil }
        return ref.libraryWorkoutId
    }

    @MainActor
    static func activeIntensityHint(appliesToSession: Bool, dayKey: String? = nil) -> String? {
        guard appliesToSession else { return nil }
        let key = dayKey ?? TrainingProgramState.dayKey(for: Date())
        guard let overlay = ReadinessDailyPlanOverlayStore.shared.overlay(for: key) else { return nil }
        return ReadinessDailyPlanAdjustment.intensityHint(rpeDelta: overlay.targetRPEDelta)
    }

    @MainActor
    static func activeOverlay(dayKey: String? = nil) -> ReadinessDailyPlanOverlay? {
        let key = dayKey ?? TrainingProgramState.dayKey(for: Date())
        return ReadinessDailyPlanOverlayStore.shared.overlay(for: key)
    }
}
