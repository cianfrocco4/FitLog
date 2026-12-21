//
//  CoachLocalTipEngineTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite
struct CoachLocalTipEngineTests {
    private let engine = CoachLocalTipEngine()

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    /// Thursday 18 Jun 2026, 15:00 UTC.
    private var now: Date { date(2026, 6, 18, 15) }

    @Test func newUser_withAndWithoutSavedWorkout() {
        let fresh = engine.tip(for: input(completedSessionCount: 0, hasSavedWorkoutsOrProgram: false))
        #expect(fresh.kind == .newUser)
        #expect(fresh.title == "Log your first workout")
        #expect(fresh.message == "Start a workout from Home, log a few sets, and your tip will adapt to what you train. Templates like Push A are a quick way to begin.")

        let saved = engine.tip(for: input(completedSessionCount: 0, hasSavedWorkoutsOrProgram: true))
        #expect(saved.kind == .newUser)
        #expect(saved.message == "Start a workout from Home, log a few sets, and your tip will adapt to what you train.")
        #expect(!saved.message.contains("Push A"))
    }

    @Test func priority_firstMatchWins() {
        let crowded = input(
            completedSessionCount: 0,
            trainedDays: Set((0..<4).map { day($0) }),
            lastSessionDate: daysAgo(10),
            sessionsLast7Days: 7,
            readiness: CoachTipReadiness(score: 20, band: .low),
            bucketHardSets14d: ["Pull": 8],
            progressionCandidate: sampleProgression
        )
        #expect(engine.tip(for: crowded).kind == .newUser)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: Set((0..<4).map { day($0) }),
            lastSessionDate: daysAgo(10),
            sessionsLast7Days: 7,
            readiness: CoachTipReadiness(score: 20, band: .low),
            bucketHardSets14d: ["Pull": 8],
            progressionCandidate: sampleProgression
        )).kind == .lowReadiness)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: Set((1..<5).map { day($0) }),
            lastSessionDate: daysAgo(10),
            sessionsLast7Days: 6,
            bucketHardSets14d: ["Pull": 8],
            progressionCandidate: sampleProgression
        )).kind == .returnAfterGap)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: Set((0..<4).map { day($0) }),
            lastSessionDate: daysAgo(1),
            sessionsLast7Days: 6,
            bucketHardSets14d: ["Pull": 8],
            progressionCandidate: sampleProgression
        )).kind == .consecutiveDays)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: [day(1)],
            lastSessionDate: daysAgo(1),
            sessionsLast7Days: 2,
            bucketHardSets14d: ["Pull": 8],
            progressionCandidate: sampleProgression
        )).kind == .balance)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: [day(1)],
            lastSessionDate: daysAgo(1),
            sessionsLast7Days: 2,
            progressionCandidate: sampleProgression
        )).kind == .progression)

        #expect(engine.tip(for: input(
            completedSessionCount: 4,
            trainedDays: [day(2)],
            lastSessionDate: daysAgo(2),
            sessionsLast7Days: 1
        )).kind == .consistency)
    }

    @Test func lowReadiness_usesScoreFromInput() {
        let tip = engine.tip(for: input(
            lastSessionDate: daysAgo(1),
            readiness: CoachTipReadiness(score: 32, band: .low)
        ))
        #expect(tip.kind == .lowReadiness)
        #expect(tip.title == "Take it a little easier today")
        #expect(tip.message.contains("32/100"))
        #expect(tip.systemImage == "leaf")
    }

    @Test func returnAfterGap_boundaryIsEightCalendarDays() {
        let seven = engine.tip(for: input(
            trainedDays: [day(7)],
            lastSessionDate: daysAgo(7),
            sessionsLast7Days: 0
        ))
        #expect(seven.kind == .consistency)
        #expect(seven.message.contains("7 days"))

        let eight = engine.tip(for: input(
            trainedDays: [day(8)],
            lastSessionDate: daysAgo(8),
            sessionsLast7Days: 0
        ))
        #expect(eight.kind == .returnAfterGap)
        #expect(eight.title == "Welcome back")
        #expect(eight.message.contains("8 days"))

        // 18 Jun 15:00 vs 10 Jun 16:00 is under 8×24h, but 8 calendar days.
        let calendarGap = engine.tip(for: input(
            trainedDays: [calendar.startOfDay(for: date(2026, 6, 10, 16))],
            lastSessionDate: date(2026, 6, 10, 16),
            sessionsLast7Days: 0
        ))
        #expect(calendarGap.kind == .returnAfterGap)

        // 11 Jun 23:00 is only 7 calendar days before 18 Jun, even though it is a long clock gap.
        let stillRecent = engine.tip(for: input(
            trainedDays: [calendar.startOfDay(for: date(2026, 6, 11, 23))],
            lastSessionDate: date(2026, 6, 11, 23),
            sessionsLast7Days: 0
        ))
        #expect(stillRecent.kind == .consistency)
        #expect(stillRecent.message.contains("7 days"))
    }

    @Test func consecutiveDays_streakOrBusyWeek() {
        let streak = engine.tip(for: input(
            trainedDays: Set((0..<4).map { day($0) }),
            lastSessionDate: day(0),
            sessionsLast7Days: 4
        ))
        #expect(streak.kind == .consecutiveDays)
        #expect(streak.message == "That's 4 training days in a row. A rest or light day now helps you come back stronger.")

        let endingYesterday = engine.tip(for: input(
            trainedDays: Set((1..<5).map { day($0) }),
            lastSessionDate: day(1),
            sessionsLast7Days: 4
        ))
        #expect(endingYesterday.kind == .consecutiveDays)
        #expect(endingYesterday.message.contains("4 training days in a row"))

        let busyWeek = engine.tip(for: input(
            trainedDays: [day(1), day(3)],
            lastSessionDate: day(1),
            sessionsLast7Days: 6
        ))
        #expect(busyWeek.kind == .consecutiveDays)
        #expect(busyWeek.message == "That's 6 training days in the last 7 days. A rest or light day now helps you come back stronger.")

        let streakBeatsWeeklyPhrasing = engine.tip(for: input(
            trainedDays: Set((0..<4).map { day($0) }),
            lastSessionDate: day(0),
            sessionsLast7Days: 6
        ))
        #expect(streakBeatsWeeklyPhrasing.message.contains("in a row"))
    }

    @Test func balance_requiresThreeSessionsAndAQuietBucket() {
        let tooFew = engine.tip(for: input(
            completedSessionCount: 2,
            trainedDays: [day(1)],
            lastSessionDate: day(1),
            sessionsLast7Days: 1,
            bucketHardSets14d: ["Pull": 8]
        ))
        #expect(tooFew.kind == .consistency)

        let push = engine.tip(for: input(
            completedSessionCount: 3,
            trainedDays: [day(1)],
            lastSessionDate: day(1),
            sessionsLast7Days: 1,
            bucketHardSets14d: ["Pull": 8]
        ))
        #expect(push.kind == .balance)
        #expect(push.title == "Balance your week")
        #expect(push.message == "No Push work logged in the last 14 days. Adding a Push session would round out your training.")

        let pull = engine.tip(for: input(
            completedSessionCount: 3,
            trainedDays: [day(1)],
            lastSessionDate: day(1),
            sessionsLast7Days: 1,
            bucketHardSets14d: ["Push": 8]
        ))
        #expect(pull.message.contains("No Pull work"))

        let coreCountsAsOtherVolume = engine.tip(for: input(
            completedSessionCount: 3,
            trainedDays: [day(1)],
            lastSessionDate: day(1),
            sessionsLast7Days: 1,
            bucketHardSets14d: ["Core": 6]
        ))
        #expect(coreCountsAsOtherVolume.kind == .balance)
        #expect(coreCountsAsOtherVolume.message.contains("No Push work"))

        let notEnoughVolume = engine.tip(for: input(
            completedSessionCount: 5,
            trainedDays: [day(1)],
            lastSessionDate: day(1),
            sessionsLast7Days: 1,
            bucketHardSets14d: ["Pull": 5, "Legs": 5]
        ))
        #expect(notEnoughVolume.kind != .balance)
    }

    @Test func progression_respectsPoundsAndKilograms() {
        let pounds = engine.tip(for: input(
            progressionCandidate: CoachTipProgression(
                exerciseName: "Bench Press",
                suggestedWeightPounds: 135,
                targetReps: "8-12"
            )
        ))
        let kilograms = engine.tip(for: input(
            progressionCandidate: CoachTipProgression(
                exerciseName: "Bench Press",
                suggestedWeightPounds: 135,
                targetReps: "8-12"
            ),
            weightUnit: .kilograms
        ))
        let poundText = WeightStoreConversion.formatDisplay(
            WeightStoreConversion.displayValue(storedPounds: 135, unit: .pounds)
        )
        let kilogramText = WeightStoreConversion.formatDisplay(
            WeightStoreConversion.displayValue(storedPounds: 135, unit: .kilograms)
        )

        #expect(pounds.kind == .progression)
        #expect(pounds.title == "Ready to progress")
        #expect(pounds.message.contains("Bench Press"))
        #expect(pounds.message.contains("\(poundText) lb"))
        #expect(pounds.message.contains("8-12 reps"))
        #expect(kilograms.message.contains("\(kilogramText) kg"))
        #expect(poundText != kilogramText)
        #expect(!kilograms.message.contains(" lb"))
        #expect(!pounds.message.contains(" kg"))

        let longName = String(repeating: "Very Long Exercise ", count: 12)
        let clipped = engine.tip(for: input(
            progressionCandidate: CoachTipProgression(
                exerciseName: longName,
                suggestedWeightPounds: 135,
                targetReps: "8-12"
            )
        ))
        #expect(clipped.message.count <= 160)
        #expect(clipped.message.contains("\(poundText) lb"))
        #expect(clipped.message.contains("8-12 reps"))
    }

    @Test func consistency_usesRecentCountOrDaysSinceLastSession() {
        let recent = engine.tip(for: input(trainedDays: [day(1)], lastSessionDate: day(1), sessionsLast7Days: 1))
        #expect(recent.kind == .consistency)
        #expect(recent.title == "Keep the streak going")
        #expect(recent.message.contains("1 session in the last 7 days"))

        let plural = engine.tip(for: input(trainedDays: [day(1), day(3)], lastSessionDate: day(1), sessionsLast7Days: 2))
        #expect(plural.message.contains("2 sessions in the last 7 days"))

        let quiet = engine.tip(for: input(
            trainedDays: [day(3)],
            lastSessionDate: day(3),
            sessionsLast7Days: 0
        ))
        #expect(quiet.message.contains("3 days ago"))
    }

    @Test func sameInput_producesIdenticalTip() {
        let sample = input(
            trainedDays: [day(9)],
            lastSessionDate: daysAgo(9),
            sessionsLast7Days: 0,
            readiness: CoachTipReadiness(score: 80, band: .good)
        )
        #expect(engine.tip(for: sample) == engine.tip(for: sample))
    }

    @Test func copyGuard_everyKindStaysShortAndNonMedical() {
        let tips: [CoachLocalTip] = [
            engine.tip(for: input(completedSessionCount: 0, hasSavedWorkoutsOrProgram: false)),
            engine.tip(for: input(readiness: CoachTipReadiness(score: 20, band: .low))),
            engine.tip(for: input(trainedDays: [day(12)], lastSessionDate: daysAgo(12), sessionsLast7Days: 0)),
            engine.tip(for: input(trainedDays: Set((0..<4).map { day($0) }), lastSessionDate: day(0), sessionsLast7Days: 4)),
            engine.tip(for: input(completedSessionCount: 3, trainedDays: [day(1)], lastSessionDate: day(1), sessionsLast7Days: 1, bucketHardSets14d: ["Legs": 6])),
            engine.tip(for: input(progressionCandidate: sampleProgression)),
            engine.tip(for: input(trainedDays: [day(1)], lastSessionDate: day(1), sessionsLast7Days: 2)),
            engine.tip(for: input(
                trainedDays: [day(1)],
                lastSessionDate: day(1),
                sessionsLast7Days: 2,
                flaggedAvoidExerciseName: "Barbell Bench Press",
                flaggedAvoidRegionTitle: "Shoulder"
            ))
        ]
        #expect(Set(tips.map(\.kind)) == Set(CoachLocalTipKind.allCases))
        let banned = ["diagnos", "injur", "pain", "overtrain", "medical"]
        #expect(CoachLocalTip.guidanceCaption == "General fitness guidance")
        for tip in tips {
            #expect(tip.title.count <= 32)
            #expect(!tip.title.isEmpty)
            #expect(tip.message.count <= 160)
            #expect(!tip.message.isEmpty)
            #expect(!tip.systemImage.isEmpty)
            let blob = (tip.title + " " + tip.message + " " + CoachLocalTip.guidanceCaption).lowercased()
            for word in banned {
                #expect(!blob.contains(word))
            }
        }
    }

    @Test @MainActor func builder_dropsZeroScoreAndTrainingLoadOnlyReadiness() throws {
        let dataVM = try makeManager()
        let preferences = makePreferences()
        let dayKey = TrainingProgramState.dayKey(for: now, calendar: calendar)

        try dataVM.readinessStore.upsert(readiness(
            dayKey: dayKey,
            score: 0,
            band: .moderate,
            components: [component(.sleep, available: true)]
        ))
        #expect(makeBuiltInput(dataVM, preferences).readiness == nil)

        try dataVM.readinessStore.upsert(readiness(
            dayKey: dayKey,
            score: 40,
            band: .low,
            components: [
                component(.trainingLoad, available: true),
                component(.sleep, available: false),
                component(.hrv, available: false)
            ]
        ))
        #expect(makeBuiltInput(dataVM, preferences).readiness == nil)

        try dataVM.readinessStore.upsert(readiness(
            dayKey: dayKey,
            score: 32,
            band: .low,
            components: [
                component(.trainingLoad, available: true),
                component(.sleep, available: true)
            ]
        ))
        let qualified = makeBuiltInput(dataVM, preferences).readiness
        #expect(qualified?.score == 32)
        #expect(qualified?.band == .low)
    }

    @Test @MainActor func builder_countsHardSetsWindowWeightUnitAndProgression() throws {
        let dataVM = try makeManager()
        let preferences = makePreferences()
        preferences.weightDisplayUnit = .kilograms

        let bench = Exercise(id: UUID(), name: "Bench Press", description: "", targetedMuscles: [.chest])
        dataVM.globalExercises = [bench]
        let workoutExercise = WorkoutExercise(
            id: UUID(),
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "8-12"
        )
        let todaySets = (0..<4).map { _ in workingSet(weight: 100, reps: 8) } + [
            LoggedSet(id: UUID(), weight: 45, reps: 10, restTime: 60, timestamp: now, isWarmup: true)
        ]
        let recent = session(exercise: workoutExercise, sets: todaySets, endedAt: now)
        let onTheWindowEdge = session(
            exercise: workoutExercise,
            sets: (0..<2).map { _ in workingSet(weight: 95, reps: 8) },
            endedAt: day(13)
        )
        let tooOld = session(
            exercise: workoutExercise,
            sets: (0..<9).map { _ in workingSet(weight: 95, reps: 8) },
            endedAt: day(14)
        )
        dataVM.completedSessions = [tooOld, onTheWindowEdge, recent]

        let built = makeBuiltInput(dataVM, preferences)
        #expect(built.weightUnit == .kilograms)
        #expect(built.hasSavedWorkoutsOrProgram == false)
        #expect(built.completedSessionCount == 3)
        #expect(built.bucketHardSets14d["Push"] == 6)
        #expect(built.sessionsLast7Days == 1)
        #expect(built.progressionCandidate == nil)
        #expect(built.readiness == nil)

        dataVM.userWorkouts = [Workout(id: UUID(), name: "Push A", exercises: [workoutExercise])]
        #expect(makeBuiltInput(dataVM, preferences).hasSavedWorkoutsOrProgram == true)

        let progressing = WorkoutExercise(
            id: UUID(),
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "8-12"
        )
        let topSets = (0..<3).map { _ in workingSet(weight: 100, reps: 12) }
        dataVM.completedSessions = [session(exercise: progressing, sets: topSets, endedAt: now)]
        let suggestion = dataVM.progressionSuggestion(for: progressing)
        #expect(suggestion?.direction == .increase)
        let candidate = makeBuiltInput(dataVM, preferences).progressionCandidate
        #expect(candidate?.exerciseName == "Bench Press")
        #expect(candidate?.suggestedWeightPounds == suggestion?.suggestedWeight)
        #expect(candidate?.targetReps == suggestion?.targetReps)

        let asKilograms = engine.tip(for: makeBuiltInput(dataVM, preferences))
        preferences.weightDisplayUnit = .pounds
        let asPounds = engine.tip(for: makeBuiltInput(dataVM, preferences))
        #expect(asKilograms.kind == .progression)
        #expect(asPounds.kind == .progression)
        #expect(asKilograms.message.contains("kg"))
        #expect(asPounds.message.contains("lb"))
        #expect(asKilograms.message != asPounds.message)
    }

    @Test @MainActor func coachUpgradeCard_snoozesForFourteenDaysWithoutHidingTipRule() {
        let preferences = makePreferences()
        let moment = Date(timeIntervalSince1970: 1_800_000_000)
        preferences.snoozeCoachUpgradeCard(from: moment)
        let deadline = PremiumPromptPolicy.homeCardSnoozeDeadline(from: moment)
        #expect(preferences.coachUpgradeCardSnoozedUntil == deadline)
        #expect(!PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: false,
            snoozedUntil: preferences.coachUpgradeCardSnoozedUntil,
            now: moment
        ))
        #expect(PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: false,
            snoozedUntil: preferences.coachUpgradeCardSnoozedUntil,
            now: deadline.addingTimeInterval(1)
        ))
        preferences.dismissedCoachUpgradeCard = true
        #expect(!PremiumPromptPolicy.shouldShowCoachUpgradeCard(
            isPremium: false,
            dismissed: true,
            snoozedUntil: nil,
            now: deadline.addingTimeInterval(1)
        ))
        #expect(engine.tip(for: input(completedSessionCount: 0)).kind == .newUser)
    }

    // MARK: - Fixtures

    private var sampleProgression: CoachTipProgression {
        CoachTipProgression(exerciseName: "Back Squat", suggestedWeightPounds: 185, targetReps: "5-8")
    }

    private func input(
        completedSessionCount: Int = 4,
        trainedDays: Set<Date> = [],
        lastSessionDate: Date? = nil,
        sessionsLast7Days: Int = 2,
        readiness: CoachTipReadiness? = nil,
        bucketHardSets14d: [String: Int] = [:],
        progressionCandidate: CoachTipProgression? = nil,
        weightUnit: WeightDisplayUnit = .pounds,
        hasSavedWorkoutsOrProgram: Bool = true,
        flaggedAvoidExerciseName: String? = nil,
        flaggedAvoidRegionTitle: String? = nil
    ) -> CoachLocalTipInput {
        let days = trainedDays.isEmpty ? [day(1)] : trainedDays
        let last = lastSessionDate ?? day(1)
        return CoachLocalTipInput(
            now: now,
            calendar: calendar,
            completedSessionCount: completedSessionCount,
            trainedDays: days,
            lastSessionDate: completedSessionCount == 0 ? nil : last,
            sessionsLast7Days: sessionsLast7Days,
            readiness: readiness,
            bucketHardSets14d: bucketHardSets14d,
            progressionCandidate: progressionCandidate,
            weightUnit: weightUnit,
            hasSavedWorkoutsOrProgram: hasSavedWorkoutsOrProgram,
            flaggedAvoidExerciseName: flaggedAvoidExerciseName,
            flaggedAvoidRegionTitle: flaggedAvoidRegionTitle
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }

    private func day(_ daysBeforeToday: Int) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -daysBeforeToday, to: today)!
    }

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .hour, value: 12, to: day(days))!
    }

    @MainActor
    private func makeManager() throws -> DataManager {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)
        return dataVM
    }

    @MainActor
    private func makePreferences() -> UserPreferences {
        let suite = UserDefaults(suiteName: "fitlog.tests.coach-tip.\(UUID().uuidString)")!
        return UserPreferences(defaults: suite)
    }

    @MainActor
    private func makeBuiltInput(_ dataVM: DataManager, _ preferences: UserPreferences) -> CoachLocalTipInput {
        CoachLocalTipInputBuilder.makeInput(
            dataVM: dataVM,
            preferences: preferences,
            now: now,
            calendar: calendar
        )
    }

    private func readiness(
        dayKey: String,
        score: Int,
        band: ReadinessBand,
        components: [ReadinessComponent]
    ) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: dayKey,
            computedAt: now,
            score: score,
            band: band,
            summary: "Test snapshot",
            components: components
        )
    }

    private func component(_ kind: ReadinessComponentKind, available: Bool) -> ReadinessComponent {
        ReadinessComponent(
            kind: kind,
            score: available ? 50 : 0,
            weight: 0.25,
            detail: kind.displayTitle,
            isAvailable: available
        )
    }

    private func workingSet(weight: Double, reps: Int) -> LoggedSet {
        LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: now, setType: .working)
    }

    private func session(exercise: WorkoutExercise, sets: [LoggedSet], endedAt: Date) -> WorkoutSession {
        let workout = Workout(id: UUID(), name: "Push", exercises: [exercise])
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: sets)]
        )
    }
}
