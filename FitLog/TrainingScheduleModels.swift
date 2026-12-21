//
//  TrainingScheduleModels.swift
//  FitLog
//

import Foundation

// MARK: - Overrides

enum ScheduleDayIntent: String, Codable, Equatable {
    case inherit
    case rest
    case workout
}

struct ScheduleDayOverride: Codable, Equatable {
    var intent: ScheduleDayIntent
    /// When `intent == .workout`, the scheduled concrete workout or slot template.
    var planRef: WorkoutPlanRef?

    init(intent: ScheduleDayIntent, planRef: WorkoutPlanRef? = nil) {
        self.intent = intent
        self.planRef = intent == .workout ? planRef : nil
    }

    /// Legacy initializer: concrete workout only.
    init(intent: ScheduleDayIntent, workoutId: UUID?) {
        self.intent = intent
        self.planRef = (intent == .workout) ? workoutId.map { .workout($0) } : nil
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intent = (try? c.decode(ScheduleDayIntent.self, forKey: .intent)) ?? .inherit
        if intent == .workout {
            if let ref = try? c.decode(WorkoutPlanRef.self, forKey: .planRef) {
                planRef = ref
            } else if let id = try? c.decode(UUID.self, forKey: .workoutId) {
                planRef = .workout(id)
            } else {
                planRef = nil
            }
        } else {
            planRef = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(intent, forKey: .intent)
        guard intent == .workout, let ref = planRef else { return }
        try c.encode(ref, forKey: .planRef)
        if case .workout(let id) = ref {
            try c.encode(id, forKey: .workoutId)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case intent, workoutId, planRef
    }
}

/// Overrides for one ISO week: keys are weekday integers `1...7` (`Calendar.Component.weekday`).
struct ScheduleWeekOverride: Codable, Equatable {
    var weekdayOverrides: [String: ScheduleDayOverride]

    init(weekdayOverrides: [String: ScheduleDayOverride] = [:]) {
        self.weekdayOverrides = weekdayOverrides
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekdayOverrides = (try? c.decode([String: ScheduleDayOverride].self, forKey: .weekdayOverrides)) ?? [:]
    }

    private enum CodingKeys: String, CodingKey {
        case weekdayOverrides
    }
}

// MARK: - Program state

struct TrainingProgramState: Codable, Equatable {
    /// Ordered cycle of workouts / slot templates scheduled in rotation.
    var cycleEntries: [WorkoutPlanRef]
    var sessionsPerWeek: Int
    /// Empty = default training-day pool (Mon–Fri). Values are `Calendar.Component.weekday` (1 = Sunday … 7 = Saturday).
    var preferredWeekdays: [Int]
    /// `yyyy-MM-dd` in the user's current calendar, start-of-day semantics for anchoring the rotation.
    var anchorDayKey: String
    /// Rotates which cycle entry maps to the first counted training day on/after the anchor (0…n-1).
    var cyclePhaseOffset: Int
    /// Training days that do not advance the rotation (e.g. missed planned workouts).
    var skippedCycleTrainingDayKeys: [String]
    var dayOverrides: [String: ScheduleDayOverride]
    var weekOverrides: [String: ScheduleWeekOverride]
    /// Day keys (`yyyy-MM-dd`) before today only; see `FrozenPlanDay`.
    var frozenCalendarDays: [String: FrozenPlanDay]

    static func empty(anchorDayKey: String) -> TrainingProgramState {
        TrainingProgramState(
            cycleEntries: [],
            sessionsPerWeek: 3,
            preferredWeekdays: [],
            anchorDayKey: anchorDayKey,
            cyclePhaseOffset: 0,
            skippedCycleTrainingDayKeys: [],
            dayOverrides: [:],
            weekOverrides: [:],
            frozenCalendarDays: [:]
        )
    }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let d = calendar.startOfDay(for: date)
        let y = calendar.component(.year, from: d)
        let m = calendar.component(.month, from: d)
        let day = calendar.component(.day, from: d)
        return String(format: "%04d-%02d-%02d", y, m, day)
    }

    static func date(fromDayKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        var comp = DateComponents()
        comp.year = y
        comp.month = m
        comp.day = d
        return calendar.date(from: comp).map { calendar.startOfDay(for: $0) }
    }

    /// e.g. `2025-W12` using the calendar's `yearForWeekOfYear` / `weekOfYear`.
    static func isoWeekKey(for date: Date, calendar: Calendar = .current) -> String {
        let y = calendar.component(.yearForWeekOfYear, from: date)
        let w = calendar.component(.weekOfYear, from: date)
        return String(format: "%d-W%02d", y, w)
    }

    /// Past-day Plan cells honor an explicit date override, then frozen history.
    /// Week overrides stay out of this path so editing the current week cannot rewrite a frozen day.
    func resolvedPastDayOverride(dayKey: String) -> ResolvedScheduleDay? {
        guard let override = dayOverrides[dayKey] else { return nil }
        switch override.intent {
        case .inherit:
            return nil
        case .rest:
            return .rest
        case .workout:
            if let ref = override.planRef { return .workout(ref) }
            return nil
        }
    }

    /// Start-of-day for each day in the `weekOfYear` interval containing `date`, ordered from `interval.start` (same as Plan tab / week override editor).
    static func orderedCalendarDaysInWeek(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        var d = interval.start
        var out: [Date] = []
        while d < interval.end {
            out.append(calendar.startOfDay(for: d))
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    init(
        cycleEntries: [WorkoutPlanRef],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        anchorDayKey: String,
        cyclePhaseOffset: Int = 0,
        skippedCycleTrainingDayKeys: [String] = [],
        dayOverrides: [String: ScheduleDayOverride],
        weekOverrides: [String: ScheduleWeekOverride],
        frozenCalendarDays: [String: FrozenPlanDay] = [:]
    ) {
        self.cycleEntries = cycleEntries
        self.sessionsPerWeek = sessionsPerWeek
        self.preferredWeekdays = preferredWeekdays
        self.anchorDayKey = anchorDayKey
        self.cyclePhaseOffset = cyclePhaseOffset
        self.skippedCycleTrainingDayKeys = skippedCycleTrainingDayKeys
        self.dayOverrides = dayOverrides
        self.weekOverrides = weekOverrides
        self.frozenCalendarDays = frozenCalendarDays
    }

    // MARK: - Legacy type for decoding old ProgramCycleEntry format

    private struct LegacyProgramCycleEntry: Codable {
        enum Kind: String, Codable { case concreteWorkout, slotTemplate }
        var kind: Kind
        var id: UUID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)

        if let refs = try? c.decode([WorkoutPlanRef].self, forKey: .cycleEntries) {
            cycleEntries = refs
        } else if let legacy = try? c.decode([LegacyProgramCycleEntry].self, forKey: .cycleEntries) {
            cycleEntries = legacy.map { entry in
                switch entry.kind {
                case .concreteWorkout: return .workout(entry.id)
                case .slotTemplate: return .workout(entry.id)
                }
            }
        } else {
            let legacyIds = (try? c.decode([UUID].self, forKey: .cycleWorkoutIds)) ?? []
            cycleEntries = legacyIds.map { .workout($0) }
        }

        sessionsPerWeek = (try? c.decode(Int.self, forKey: .sessionsPerWeek)) ?? 3
        preferredWeekdays = (try? c.decode([Int].self, forKey: .preferredWeekdays)) ?? []
        anchorDayKey = (try? c.decode(String.self, forKey: .anchorDayKey)) ?? Self.dayKey(for: Date())
        cyclePhaseOffset = (try? c.decode(Int.self, forKey: .cyclePhaseOffset)) ?? 0
        skippedCycleTrainingDayKeys = (try? c.decode([String].self, forKey: .skippedCycleTrainingDayKeys)) ?? []
        dayOverrides = (try? c.decode([String: ScheduleDayOverride].self, forKey: .dayOverrides)) ?? [:]
        weekOverrides = (try? c.decode([String: ScheduleWeekOverride].self, forKey: .weekOverrides)) ?? [:]
        frozenCalendarDays = (try? c.decode([String: FrozenPlanDay].self, forKey: .frozenCalendarDays)) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(cycleEntries, forKey: .cycleEntries)
        try c.encode(sessionsPerWeek, forKey: .sessionsPerWeek)
        try c.encode(preferredWeekdays, forKey: .preferredWeekdays)
        try c.encode(anchorDayKey, forKey: .anchorDayKey)
        try c.encode(cyclePhaseOffset, forKey: .cyclePhaseOffset)
        try c.encode(skippedCycleTrainingDayKeys, forKey: .skippedCycleTrainingDayKeys)
        try c.encode(dayOverrides, forKey: .dayOverrides)
        try c.encode(weekOverrides, forKey: .weekOverrides)
        if !frozenCalendarDays.isEmpty {
            try c.encode(frozenCalendarDays, forKey: .frozenCalendarDays)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case cycleEntries, cycleWorkoutIds, sessionsPerWeek, preferredWeekdays, anchorDayKey, cyclePhaseOffset, skippedCycleTrainingDayKeys, dayOverrides, weekOverrides, frozenCalendarDays
    }
}

// MARK: - Resolved assignment (for UI)

enum ResolvedScheduleDay: Equatable {
    case rest
    case unscheduled
    /// Concrete workout definition or slot template scheduled for this day.
    case workout(WorkoutPlanRef)
}

// MARK: - Frozen past calendar (rotation-stable history)

/// Persisted snapshot for calendar days strictly before "today" so changing the split / anchor / weekly pattern does not rewrite what the Plan tab showed historically.
struct FrozenPlanDay: Codable, Equatable {
    enum Kind: String, Codable {
        case rest
        case unscheduled
        case workout
    }

    var kind: Kind
    /// Set when `kind == .workout`.
    var workoutRef: WorkoutPlanRef?

    init(kind: Kind, workoutRef: WorkoutPlanRef? = nil) {
        self.kind = kind
        self.workoutRef = workoutRef
    }

    init(resolved: ResolvedScheduleDay) {
        switch resolved {
        case .rest:
            self.kind = .rest
            self.workoutRef = nil
        case .unscheduled:
            self.kind = .unscheduled
            self.workoutRef = nil
        case .workout(let ref):
            self.kind = .workout
            self.workoutRef = ref
        }
    }

    func asResolved() -> ResolvedScheduleDay {
        switch kind {
        case .rest:
            return .rest
        case .unscheduled:
            return .unscheduled
        case .workout:
            if let ref = workoutRef {
                return .workout(ref)
            }
            return .unscheduled
        }
    }
}

// MARK: - Plan ref remapping (template id collision migration)

extension TrainingProgramState {
    /// Rewrites plan references when a migrated template received a new library id.
    func remappingWorkoutPlanRefs(_ map: [UUID: UUID]) -> TrainingProgramState {
        guard !map.isEmpty else { return self }
        func mapRef(_ ref: WorkoutPlanRef) -> WorkoutPlanRef {
            if let n = map[ref.libraryWorkoutId] { return .workout(n) }
            return ref
        }
        var p = self
        p.cycleEntries = p.cycleEntries.map(mapRef)
        var nextDay: [String: ScheduleDayOverride] = [:]
        for (k, o) in p.dayOverrides {
            var oo = o
            if oo.intent == .workout, let pr = oo.planRef {
                oo.planRef = mapRef(pr)
            }
            nextDay[k] = oo
        }
        p.dayOverrides = nextDay
        var nextWeek: [String: ScheduleWeekOverride] = [:]
        for (wk, w) in p.weekOverrides {
            var ww = w
            var wmap: [String: ScheduleDayOverride] = [:]
            for (d, o) in w.weekdayOverrides {
                var oo = o
                if oo.intent == .workout, let pr = oo.planRef {
                    oo.planRef = mapRef(pr)
                }
                wmap[d] = oo
            }
            ww.weekdayOverrides = wmap
            nextWeek[wk] = ww
        }
        p.weekOverrides = nextWeek
        var nextFrozen: [String: FrozenPlanDay] = [:]
        for (k, fd) in p.frozenCalendarDays {
            var f = fd
            if f.kind == .workout, let wr = f.workoutRef {
                f.workoutRef = mapRef(wr)
            }
            nextFrozen[k] = f
        }
        p.frozenCalendarDays = nextFrozen
        return p
    }
}
