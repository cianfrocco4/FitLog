//
//  WorkoutAnalyticsCalculatorTests.swift
//  FitLogTests
//
//  Pure unit tests for week-summary / training-load calculations extracted
//  from the app façade. Façade parity cases confirm forwarding is identical.
//

import Foundation
import Testing
@testable import FitLog

struct WorkoutAnalyticsCalculatorTests {

    // MARK: - workoutsThisWeek

    @Test func workoutsThisWeek_countsSessionsInsideSevenDayWindow() {
        let now = date(2026, 6, 28, 12, 0)
        let sessions = [
            makeSession(endedAt: now.addingTimeInterval(-2 * 24 * 3600), hardSetCount: 1),
            makeSession(endedAt: now.addingTimeInterval(-6 * 24 * 3600), hardSetCount: 1)
        ]
        #expect(WorkoutAnalyticsCalculator.workoutsThisWeek(completedSessions: sessions, now: now) == 2)
    }

    @Test func workoutsThisWeek_excludesSessionsOlderThanSevenDays() {
        let now = date(2026, 6, 28, 12, 0)
        let sessions = [
            makeSession(endedAt: now.addingTimeInterval(-7 * 24 * 3600), hardSetCount: 1),
            makeSession(endedAt: now.addingTimeInterval(-(7 * 24 * 3600 + 1)), hardSetCount: 1),
            makeSession(endedAt: now.addingTimeInterval(-3600), hardSetCount: 1)
        ]
        #expect(WorkoutAnalyticsCalculator.workoutsThisWeek(completedSessions: sessions, now: now) == 1)
    }

    @Test func workoutsThisWeek_emptyHistory_isZero() {
        #expect(WorkoutAnalyticsCalculator.workoutsThisWeek(completedSessions: [], now: Date()) == 0)
    }

    @Test func workoutsThisWeek_inProgressSessionWithoutEndTime_countsAsNow() {
        let now = date(2026, 6, 28, 12, 0)
        let inProgress = makeSession(
            startTime: now.addingTimeInterval(-1800),
            endTime: nil,
            hardSetCount: 1
        )
        #expect(WorkoutAnalyticsCalculator.workoutsThisWeek(completedSessions: [inProgress], now: now) == 1)
    }

    // MARK: - trainingLoadMetrics(now:)

    @Test func trainingLoadMetrics_countsHardSetsInside72hWindow() {
        let now = date(2026, 6, 28, 18, 0)
        let sessions = [
            makeSession(endedAt: now.addingTimeInterval(-24 * 3600), hardSetCount: 5),
            makeSession(endedAt: now.addingTimeInterval(-(72 * 3600)), hardSetCount: 3)
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: sessions, now: now)
        #expect(metrics.recentHardSets == 8)
    }

    @Test func trainingLoadMetrics_ignoresSessionsOutside72hWindow() {
        let now = date(2026, 6, 28, 18, 0)
        let sessions = [
            makeSession(endedAt: now.addingTimeInterval(-(73 * 3600)), hardSetCount: 4),
            makeSession(endedAt: now.addingTimeInterval(-24 * 3600), hardSetCount: 2)
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: sessions, now: now)
        #expect(metrics.recentHardSets == 2)
    }

    @Test func trainingLoadMetrics_excludesWarmupCardioAndTimedSets() {
        let now = date(2026, 6, 28, 18, 0)
        let endedAt = now.addingTimeInterval(-3600)
        let sessions = [
            makeSession(
                endedAt: endedAt,
                sets: [
                    (reps: 10, setType: .warmup, cardio: false),
                    (reps: 8, setType: .working, cardio: false),
                    (reps: 30, setType: .timed, cardio: false),
                    (reps: 0, setType: .steadyState, cardio: true),
                    (reps: 6, setType: .dropSet, cardio: false),
                    (reps: 5, setType: .failure, cardio: false),
                    (reps: 12, setType: .amrap, cardio: false),
                    (reps: 0, setType: .working, cardio: false)
                ]
            )
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: sessions, now: now)
        #expect(metrics.recentHardSets == 4)
    }

    @Test func trainingLoadMetrics_baselineUses28DayAverageWithFloorOfSix() {
        let now = date(2026, 6, 28, 18, 0)
        let empty = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: [], now: now)
        #expect(empty.recentHardSets == 0)
        #expect(empty.typicalHardSets72h == 6)

        let sessions = (0..<7).map { dayOffset in
            makeSession(
                endedAt: now.addingTimeInterval(-Double(dayOffset * 24 * 3600)),
                hardSetCount: 3
            )
        }
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: sessions, now: now)
        let expected = max(6.0, (21.0 / 28.0) * 3.0)
        #expect(metrics.typicalHardSets72h == expected)
        #expect(metrics.typicalHardSets72h == 6)
    }

    @Test func trainingLoadMetrics_baselineAboveFloor_usesDailyAverageTimesThree() {
        let now = date(2026, 6, 28, 18, 0)
        let sessions = (0..<28).map { dayOffset in
            makeSession(
                endedAt: now.addingTimeInterval(-Double(dayOffset * 24 * 3600)),
                hardSetCount: 4
            )
        }
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: sessions, now: now)
        #expect(metrics.typicalHardSets72h == 12)
    }

    @Test func trainingLoadMetrics_sessionsWithoutEndTime_areExcludedFromLoad() {
        let now = date(2026, 6, 28, 18, 0)
        let inProgress = makeSession(startTime: now.addingTimeInterval(-1800), endTime: nil, hardSetCount: 9)
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(completedSessions: [inProgress], now: now)
        #expect(metrics.recentHardSets == 0)
        #expect(metrics.typicalHardSets72h == 6)
    }

    // MARK: - trainingLoadMetrics(forMorningOf:)

    @Test func morningLoad_excludesSessionsEndingOnOrAfterDayStart() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let sessions = [
            makeSession(endedAt: dayStart.addingTimeInterval(-2 * 3600), hardSetCount: 4),
            makeSession(endedAt: dayStart, hardSetCount: 20),
            makeSession(endedAt: morning.addingTimeInterval(3 * 3600), hardSetCount: 20)
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: sessions,
            forMorningOf: morning,
            calendar: calendar
        )
        #expect(metrics.recentHardSets == 4)
    }

    @Test func morningLoad_72hLowerBoundIsInclusive() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 9, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let lowerBound = dayStart.addingTimeInterval(-72 * 3600)
        let sessions = [
            makeSession(endedAt: lowerBound, hardSetCount: 1),
            makeSession(endedAt: lowerBound.addingTimeInterval(-1), hardSetCount: 2)
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: sessions,
            forMorningOf: morning,
            calendar: calendar
        )
        #expect(metrics.recentHardSets == 1)
    }

    @Test func morningLoad_noHistory_usesPrior18() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: [],
            forMorningOf: morning,
            calendar: calendar
        )
        #expect(metrics.recentHardSets == 0)
        #expect(metrics.typicalHardSets72h == 18)
    }

    @Test func morningLoad_partialHistory_blendsTowardPrior18() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let sessions = [
            makeSession(
                endedAt: calendar.date(byAdding: .day, value: -1, to: dayStart)!.addingTimeInterval(18 * 3600),
                hardSetCount: 20
            )
        ]
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: sessions,
            forMorningOf: morning,
            calendar: calendar
        )
        let historyDays = 1.0
        let observedTypical = (20.0 / historyDays) * 3.0
        let weight = historyDays / 28.0
        let expected = max(weight * observedTypical + (1.0 - weight) * 18.0, 6.0)
        #expect(metrics.recentHardSets == 20)
        #expect(metrics.typicalHardSets72h == expected)
    }

    @Test func morningLoad_full28DayHistory_matchesLegacyAverage() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let sessions = (1...28).map { offset in
            makeSession(
                endedAt: calendar.date(byAdding: .day, value: -offset, to: dayStart)!.addingTimeInterval(18 * 3600),
                hardSetCount: 4
            )
        }
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: sessions,
            forMorningOf: morning,
            calendar: calendar
        )
        let total = 28.0 * 4.0
        let legacy = max(6.0, total / 28.0 * 3.0)
        #expect(metrics.typicalHardSets72h == legacy)
    }

    @Test func morningLoad_lowObservedVolume_stillFloorsAtSix() {
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let sessions = (1...28).map { offset in
            makeSession(
                endedAt: calendar.date(byAdding: .day, value: -offset, to: dayStart)!.addingTimeInterval(18 * 3600),
                hardSetCount: 0
            )
        }
        let metrics = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: sessions,
            forMorningOf: morning,
            calendar: calendar
        )
        #expect(metrics.typicalHardSets72h == 6)
    }

    // MARK: - firstWorkoutStart

    @Test func firstWorkoutStart_picksEarliestCompletedStartInDayWindow() {
        let calendar = nyCalendar()
        let day = date(2026, 6, 28, 12, 0, calendar: calendar)
        let now = date(2026, 6, 28, 18, 0, calendar: calendar)
        let later = makeSession(
            startTime: date(2026, 6, 28, 10, 0, calendar: calendar),
            endTime: date(2026, 6, 28, 11, 0, calendar: calendar),
            hardSetCount: 1
        )
        let earlier = makeSession(
            startTime: date(2026, 6, 28, 7, 30, calendar: calendar),
            endTime: date(2026, 6, 28, 8, 30, calendar: calendar),
            hardSetCount: 1
        )
        let start = WorkoutAnalyticsCalculator.firstWorkoutStart(
            completedSessions: [later, earlier],
            on: day,
            calendar: calendar,
            now: now
        )
        #expect(start == earlier.startTime)
    }

    @Test func firstWorkoutStart_includesInProgressActiveStarts() {
        let calendar = nyCalendar()
        let day = date(2026, 6, 28, 12, 0, calendar: calendar)
        let now = date(2026, 6, 28, 18, 0, calendar: calendar)
        let completed = makeSession(
            startTime: date(2026, 6, 28, 11, 0, calendar: calendar),
            endTime: date(2026, 6, 28, 12, 0, calendar: calendar),
            hardSetCount: 1
        )
        let activeStart = date(2026, 6, 28, 9, 0, calendar: calendar)
        let persistedStart = date(2026, 6, 28, 8, 15, calendar: calendar)
        let start = WorkoutAnalyticsCalculator.firstWorkoutStart(
            completedSessions: [completed],
            on: day,
            calendar: calendar,
            now: now,
            activeSessionStart: activeStart,
            persistedActiveSessionStart: persistedStart
        )
        #expect(start == persistedStart)
    }

    @Test func firstWorkoutStart_respectsHalfOpenDayWindow() {
        let calendar = nyCalendar()
        let day = date(2026, 6, 28, 12, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: day)
        let now = date(2026, 6, 28, 18, 0, calendar: calendar)
        let beforeDay = makeSession(
            startTime: dayStart.addingTimeInterval(-1),
            endTime: dayStart.addingTimeInterval(1800),
            hardSetCount: 1
        )
        let atNow = makeSession(
            startTime: now,
            endTime: now.addingTimeInterval(1800),
            hardSetCount: 1
        )
        let atDayStart = makeSession(
            startTime: dayStart,
            endTime: dayStart.addingTimeInterval(1800),
            hardSetCount: 1
        )
        let justBeforeNow = makeSession(
            startTime: now.addingTimeInterval(-1),
            endTime: now.addingTimeInterval(1800),
            hardSetCount: 1
        )

        #expect(
            WorkoutAnalyticsCalculator.firstWorkoutStart(
                completedSessions: [beforeDay, atNow],
                on: day,
                calendar: calendar,
                now: now,
                activeSessionStart: now,
                persistedActiveSessionStart: dayStart.addingTimeInterval(-60)
            ) == nil
        )
        #expect(
            WorkoutAnalyticsCalculator.firstWorkoutStart(
                completedSessions: [atDayStart, justBeforeNow],
                on: day,
                calendar: calendar,
                now: now
            ) == dayStart
        )
    }

    @Test func firstWorkoutStart_emptyHistory_returnsNil() {
        let calendar = nyCalendar()
        let day = date(2026, 6, 28, 12, 0, calendar: calendar)
        #expect(
            WorkoutAnalyticsCalculator.firstWorkoutStart(
                completedSessions: [],
                on: day,
                calendar: calendar,
                now: date(2026, 6, 28, 18, 0, calendar: calendar)
            ) == nil
        )
    }

    // MARK: - Weekly goal / glance / recap

    @Test func resolvedWeeklySessionGoal_prefersDynamicProgramPlannedSessions() {
        let program = legacyProgram(sessionsPerWeek: 5)
        let scorecard = makeScorecard(planned: 3.4, actual: 2)
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: scorecard,
                trainingProgram: program
            ) == 3
        )
    }

    @Test func resolvedWeeklySessionGoal_busyWeekDoesNotFallBackToLegacyCycle() {
        let program = legacyProgram(sessionsPerWeek: 4)
        let scorecard = makeScorecard(planned: 0, actual: 0)
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: scorecard,
                trainingProgram: program
            ) == nil
        )
    }

    @Test func resolvedWeeklySessionGoal_scorecardWithoutSessionsMetric_returnsNil() {
        let program = legacyProgram(sessionsPerWeek: 4)
        let scorecard = makeScorecard(planned: 4, actual: 1, includeSessionsMetric: false)
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: scorecard,
                trainingProgram: program
            ) == nil
        )
    }

    @Test func resolvedWeeklySessionGoal_legacyCycle_clampsBetweenOneAndSeven() {
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: nil,
                trainingProgram: legacyProgram(sessionsPerWeek: 0)
            ) == 1
        )
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: nil,
                trainingProgram: legacyProgram(sessionsPerWeek: 9)
            ) == 7
        )
        #expect(
            WorkoutAnalyticsCalculator.resolvedWeeklySessionGoal(
                scorecard: nil,
                trainingProgram: TrainingProgramState.empty(anchorDayKey: "2026-06-28")
            ) == nil
        )
    }

    @Test func dynamicProgramCompletedSessionsThisWeek_roundsActual() {
        #expect(
            WorkoutAnalyticsCalculator.dynamicProgramCompletedSessionsThisWeek(
                scorecard: makeScorecard(planned: 4, actual: 2.6)
            ) == 3
        )
        #expect(
            WorkoutAnalyticsCalculator.dynamicProgramCompletedSessionsThisWeek(scorecard: nil) == nil
        )
        #expect(
            WorkoutAnalyticsCalculator.dynamicProgramCompletedSessionsThisWeek(
                scorecard: makeScorecard(planned: 4, actual: 2, includeSessionsMetric: false)
            ) == nil
        )
    }

    @Test func weekAtAGlance_marksWorkoutDaysAndCountsWeekSessions() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let monday = calendar.date(byAdding: .day, value: 1, to: weekInterval.start)!
        let sessions = [
            makeSession(endedAt: monday.addingTimeInterval(18 * 3600), hardSetCount: 1),
            makeSession(endedAt: weekInterval.start.addingTimeInterval(-3600), hardSetCount: 1)
        ]
        let glance = WorkoutAnalyticsCalculator.weekAtAGlance(
            completedSessions: sessions,
            weeklyGoal: 4,
            creditedSessionsThisWeek: nil,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(glance.days.count == 7)
        #expect(glance.completedCount == 1)
        #expect(glance.weeklyGoal == 4)
        #expect(glance.days.contains { calendar.isDate($0.date, inSameDayAs: monday) && $0.hasWorkout })
        #expect(glance.isoWeekKey == TrainingProgramState.isoWeekKey(for: reference, calendar: calendar))
    }

    @Test func weekAtAGlance_usesCreditedCountWhenGoalIsActive() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let sessions = [
            makeSession(endedAt: weekInterval.start.addingTimeInterval(10 * 3600), hardSetCount: 1),
            makeSession(endedAt: weekInterval.start.addingTimeInterval(34 * 3600), hardSetCount: 1)
        ]
        let glance = WorkoutAnalyticsCalculator.weekAtAGlance(
            completedSessions: sessions,
            weeklyGoal: 3,
            creditedSessionsThisWeek: 1,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(glance.completedCount == 1)
        #expect(glance.weeklyGoal == 3)
    }

    @Test func weekAtAGlance_emptyHistory_hasZeroCompletedAndNoWorkoutDays() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let glance = WorkoutAnalyticsCalculator.weekAtAGlance(
            completedSessions: [],
            weeklyGoal: nil,
            creditedSessionsThisWeek: nil,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(glance.completedCount == 0)
        #expect(glance.weeklyGoal == nil)
        #expect(glance.days.allSatisfy { !$0.hasWorkout })
    }

    @Test func lastCompletedDate_returnsMostRecentMatchingLibraryWorkout() {
        let libraryId = UUID()
        let otherId = UUID()
        let older = date(2026, 6, 20, 18, 0)
        let newer = date(2026, 6, 27, 18, 0)
        let sessions = [
            makeSession(endedAt: older, hardSetCount: 1, libraryWorkoutId: libraryId),
            makeSession(endedAt: newer, hardSetCount: 1, libraryWorkoutId: libraryId),
            makeSession(endedAt: date(2026, 6, 28, 18, 0), hardSetCount: 1, libraryWorkoutId: otherId),
            makeSession(startTime: date(2026, 6, 28, 19, 0), endTime: nil, hardSetCount: 1, libraryWorkoutId: libraryId)
        ]
        #expect(
            WorkoutAnalyticsCalculator.lastCompletedDate(
                completedSessions: sessions,
                forLibraryWorkoutId: libraryId
            ) == newer
        )
        #expect(
            WorkoutAnalyticsCalculator.lastCompletedDate(
                completedSessions: [],
                forLibraryWorkoutId: libraryId
            ) == nil
        )
    }

    @Test func recentCompletedLibraryWorkoutIds_uniqueMostRecentFirstHonorsLimit() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let sessions = [
            makeSession(endedAt: date(2026, 6, 20, 18, 0), hardSetCount: 1, libraryWorkoutId: a),
            makeSession(endedAt: date(2026, 6, 27, 18, 0), hardSetCount: 1, libraryWorkoutId: b),
            makeSession(endedAt: date(2026, 6, 26, 18, 0), hardSetCount: 1, libraryWorkoutId: a),
            makeSession(endedAt: date(2026, 6, 28, 18, 0), hardSetCount: 1, libraryWorkoutId: c),
            makeSession(endedAt: date(2026, 6, 25, 18, 0), hardSetCount: 1)
        ]
        #expect(
            WorkoutAnalyticsCalculator.recentCompletedLibraryWorkoutIds(
                completedSessions: sessions,
                limit: 2
            ) == [c, b]
        )
        #expect(
            WorkoutAnalyticsCalculator.recentCompletedLibraryWorkoutIds(
                completedSessions: [],
                limit: 4
            ).isEmpty
        )
    }

    @Test func weeklyRecapSummary_aggregatesVolumeSetsAndPriorWeek() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let thisWeekEnd = weekInterval.start.addingTimeInterval(20 * 3600)
        let priorWeekEnd = weekInterval.start.addingTimeInterval(-20 * 3600)
        let sessions = [
            makeSession(
                endedAt: thisWeekEnd,
                sets: [
                    (reps: 10, setType: .working, cardio: false),
                    (reps: 8, setType: .warmup, cardio: false)
                ]
            ),
            makeSession(
                endedAt: priorWeekEnd,
                sets: [(reps: 5, setType: .working, cardio: false)]
            )
        ]
        let recap = WorkoutAnalyticsCalculator.weeklyRecapSummary(
            completedSessions: sessions,
            weeklyGoal: 1,
            creditedSessionsThisWeek: nil,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(recap?.sessionsThisWeek == 1)
        #expect(recap?.sessionsPriorWeek == 1)
        #expect(recap?.setsThisWeek == 2)
        #expect(recap?.volumeThisWeekLbRep == 1000)
        #expect(recap?.volumePriorWeekLbRep == 500)
        #expect(recap?.metWeeklyGoal == true)
        #expect(recap?.shouldShowRecapCard == true)
        #expect(recap?.volumeChangeFraction == 1.0)
    }

    @Test func weeklyRecapSummary_unmetGoalAndEmptyState() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let empty = WorkoutAnalyticsCalculator.weeklyRecapSummary(
            completedSessions: [],
            weeklyGoal: 3,
            creditedSessionsThisWeek: nil,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(empty?.sessionsThisWeek == 0)
        #expect(empty?.metWeeklyGoal == false)
        #expect(empty?.shouldShowRecapCard == false)
        #expect(empty?.volumeChangeFraction == nil)

        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let sessions = [
            makeSession(endedAt: weekInterval.start.addingTimeInterval(12 * 3600), hardSetCount: 1),
            makeSession(endedAt: weekInterval.start.addingTimeInterval(36 * 3600), hardSetCount: 1)
        ]
        let unmet = WorkoutAnalyticsCalculator.weeklyRecapSummary(
            completedSessions: sessions,
            weeklyGoal: 3,
            creditedSessionsThisWeek: 1,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(unmet?.sessionsThisWeek == 2)
        #expect(unmet?.weeklyGoal == 3)
        #expect(unmet?.metWeeklyGoal == false)
    }

    @Test func weeklyRecapSummary_nilGoal_isNeverMet() {
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let recap = WorkoutAnalyticsCalculator.weeklyRecapSummary(
            completedSessions: [
                makeSession(endedAt: weekInterval.start.addingTimeInterval(12 * 3600), hardSetCount: 1)
            ],
            weeklyGoal: nil,
            creditedSessionsThisWeek: 4,
            referenceDate: reference,
            calendar: calendar
        )
        #expect(recap?.weeklyGoal == nil)
        #expect(recap?.metWeeklyGoal == false)
        #expect(recap?.shouldShowRecapCard == true)
    }

    // MARK: - Façade parity

    @Test @MainActor func facade_trainingLoadMetrics_matchesCalculator() throws {
        let dataVM = try makeManager()
        let now = date(2026, 6, 28, 18, 0)
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        dataVM.completedSessions = [
            makeSession(endedAt: now.addingTimeInterval(-10 * 3600), hardSetCount: 6),
            makeSession(
                endedAt: calendar.startOfDay(for: morning).addingTimeInterval(-5 * 3600),
                hardSetCount: 4
            )
        ]

        let facadeNow = dataVM.trainingLoadMetrics(now: now)
        let calculatorNow = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: dataVM.completedSessions,
            now: now
        )
        #expect(facadeNow.recentHardSets == calculatorNow.recentHardSets)
        #expect(facadeNow.typicalHardSets72h == calculatorNow.typicalHardSets72h)

        let facadeMorning = dataVM.trainingLoadMetrics(forMorningOf: morning, calendar: calendar)
        let calculatorMorning = WorkoutAnalyticsCalculator.trainingLoadMetrics(
            completedSessions: dataVM.completedSessions,
            forMorningOf: morning,
            calendar: calendar
        )
        #expect(facadeMorning.recentHardSets == calculatorMorning.recentHardSets)
        #expect(facadeMorning.typicalHardSets72h == calculatorMorning.typicalHardSets72h)
    }

    @Test @MainActor func facade_weekSummaryAndFirstStart_matchCalculator() throws {
        let dataVM = try makeManager()
        let calendar = nyCalendar()
        let reference = date(2026, 6, 28, 12, 0, calendar: calendar)
        let now = date(2026, 6, 28, 18, 0, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: reference)!
        let libraryId = UUID()
        dataVM.trainingProgram = legacyProgram(sessionsPerWeek: 3)
        dataVM.completedSessions = [
            makeSession(
                startTime: date(2026, 6, 28, 9, 0, calendar: calendar),
                endTime: date(2026, 6, 28, 10, 0, calendar: calendar),
                hardSetCount: 2,
                libraryWorkoutId: libraryId
            ),
            makeSession(
                endedAt: weekInterval.start.addingTimeInterval(15 * 3600),
                hardSetCount: 1,
                libraryWorkoutId: libraryId
            )
        ]
        let active = makeSession(
            startTime: date(2026, 6, 28, 8, 0, calendar: calendar),
            endTime: nil,
            hardSetCount: 0
        )
        #expect(dataVM.sessionStore.upsertActiveSession(active))

        let goal = 3
        #expect(dataVM.workoutsThisWeek == WorkoutAnalyticsCalculator.workoutsThisWeek(
            completedSessions: dataVM.completedSessions
        ))
        #expect(
            dataVM.weekAtAGlance(referenceDate: reference, calendar: calendar)
                == WorkoutAnalyticsCalculator.weekAtAGlance(
                    completedSessions: dataVM.completedSessions,
                    weeklyGoal: goal,
                    creditedSessionsThisWeek: nil,
                    referenceDate: reference,
                    calendar: calendar
                )
        )
        #expect(
            dataVM.weeklyRecapSummary(referenceDate: reference, calendar: calendar)
                == WorkoutAnalyticsCalculator.weeklyRecapSummary(
                    completedSessions: dataVM.completedSessions,
                    weeklyGoal: goal,
                    creditedSessionsThisWeek: nil,
                    referenceDate: reference,
                    calendar: calendar
                )
        )
        #expect(
            dataVM.firstWorkoutStart(on: reference, calendar: calendar, now: now)
                == WorkoutAnalyticsCalculator.firstWorkoutStart(
                    completedSessions: dataVM.completedSessions,
                    on: reference,
                    calendar: calendar,
                    now: now,
                    persistedActiveSessionStart: active.startTime
                )
        )
        let expectedLast = dataVM.completedSessions.compactMap(\.endTime).max()
        #expect(dataVM.lastCompletedDate(forLibraryWorkoutId: libraryId) == expectedLast)
        #expect(dataVM.recentCompletedLibraryWorkoutIds(limit: 4) == [libraryId])
        #expect(dataVM.weekAtAGlance(referenceDate: reference, calendar: calendar).weeklyGoal == 3)
    }

    // MARK: - Fixtures

    private func nyCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        _ minute: Int,
        calendar: Calendar? = nil
    ) -> Date {
        let calendar = calendar ?? nyCalendar()
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func makeSession(
        endedAt: Date,
        hardSetCount: Int,
        libraryWorkoutId: UUID? = nil
    ) -> WorkoutSession {
        makeSession(
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: hardSetCount),
            libraryWorkoutId: libraryWorkoutId
        )
    }

    private func makeSession(
        endedAt: Date,
        sets: [(reps: Int, setType: ExerciseSetType, cardio: Bool)],
        libraryWorkoutId: UUID? = nil
    ) -> WorkoutSession {
        makeSession(
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            sets: sets,
            libraryWorkoutId: libraryWorkoutId
        )
    }

    private func makeSession(
        startTime: Date,
        endTime: Date?,
        hardSetCount: Int,
        libraryWorkoutId: UUID? = nil
    ) -> WorkoutSession {
        makeSession(
            startTime: startTime,
            endTime: endTime,
            sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: hardSetCount),
            libraryWorkoutId: libraryWorkoutId
        )
    }

    private func makeSession(
        startTime: Date,
        endTime: Date?,
        sets: [(reps: Int, setType: ExerciseSetType, cardio: Bool)],
        libraryWorkoutId: UUID? = nil
    ) -> WorkoutSession {
        let workout = Workout(id: UUID(), name: "Test", exercises: [])
        let stamp = endTime ?? startTime
        let loggedSets = sets.map { spec in
            LoggedSet(
                id: UUID(),
                weight: spec.cardio ? 0 : 100,
                reps: spec.reps,
                restTime: 90,
                timestamp: stamp,
                setType: spec.setType,
                cardioMetrics: spec.cardio
                    ? CardioMetrics(durationSec: 600, source: .manual)
                    : nil
            )
        }
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")),
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: startTime,
            endTime: endTime,
            exerciseLogs: loggedSets.isEmpty
                ? []
                : [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: loggedSets)],
            sessionPlanOrigin: libraryWorkoutId.map { .workout($0) }
        )
    }

    private func legacyProgram(sessionsPerWeek: Int) -> TrainingProgramState {
        TrainingProgramState(
            cycleEntries: [.workout(UUID())],
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: [2, 4, 6],
            anchorDayKey: "2026-06-28",
            dayOverrides: [:],
            weekOverrides: [:]
        )
    }

    private func makeScorecard(
        planned: Double,
        actual: Double,
        includeSessionsMetric: Bool = true
    ) -> WeekGoalScorecard {
        let metrics: [MetricProgress]
        if includeSessionsMetric {
            metrics = [
                MetricProgress(kind: .sessionsPerWeek, planned: planned, actual: actual, isPrimary: true)
            ]
        } else {
            metrics = [
                MetricProgress(kind: .weeklyHardSets, planned: 40, actual: 12, isPrimary: true)
            ]
        }
        return WeekGoalScorecard(
            weekStart: date(2026, 6, 28, 0, 0),
            isoWeekKey: "2026-W26",
            owningBlockId: nil,
            weekInBlock: 1,
            isDeloadWeek: false,
            metrics: metrics,
            status: .onTrack,
            statusSentence: ""
        )
    }

    @MainActor
    private func makeManager() throws -> DataManager {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        return DataManagerTestSupport.makeManager(container: container)
    }
}
