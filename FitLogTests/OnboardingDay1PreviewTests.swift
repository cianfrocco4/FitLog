//
//  OnboardingDay1PreviewTests.swift
//  FitLogTests
//
//  Day-1 preview generation per starting path, Start Now vs Later handoff,
//  and the optional nagging-aches limitation drafts.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("Onboarding Day-1 preview")
@MainActor
struct OnboardingDay1PreviewTests {
    private let library = StrengthExerciseSeed.allExercises()

    @Test func planWeek_lowFrequencyUsesFullBodyWithDuration() {
        let preview = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 2,
            library: library
        )
        #expect(preview.workoutName == "Full body")
        #expect(preview.exerciseCount == WorkoutCreationFocus.fullBody.starterPlanLines.count)
        #expect(preview.exerciseNames.contains("Back Squat (High Bar)"))
        #expect(preview.estimatedDurationMinutes == HomeWorkoutFormatting.estimatedDurationMinutes(exerciseCount: preview.exerciseCount))
        #expect(preview.durationSummary == "~\(preview.estimatedDurationMinutes) min")
        #expect(preview.cycleWorkouts.map(\.name) == ["Full body"])
        #expect(preview.limitationNote == nil)
    }

    @Test func planWeek_threeSessionsStartsOnPushA() {
        let preview = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: library
        )
        #expect(preview.workoutName == "Push A")
        #expect(preview.exerciseNames.contains("Barbell Bench Press"))
        #expect(preview.exerciseCount == WorkoutCreationFocus.push.starterPlanLines.count)
        #expect(preview.estimatedDurationMinutes >= 15)
        #expect(preview.cycleWorkouts.map(\.name) == ["Push A", "Pull A", "Legs A"])
    }

    @Test func logWorkout_previewsPushA() {
        let preview = OnboardingDay1PreviewFactory.make(
            path: .logWorkout,
            sessionsPerWeek: 4,
            library: library
        )
        #expect(preview.path == .logWorkout)
        #expect(preview.workoutName == "Push A")
        #expect(!preview.exercises.isEmpty)
        #expect(preview.estimatedDurationMinutes == HomeWorkoutFormatting.estimatedDurationMinutes(exerciseCount: preview.exerciseCount))
    }

    @Test func exploreSkipAndCSV_eachProduceADeterministicPreview() {
        let explore = OnboardingDay1PreviewFactory.make(path: .explore, sessionsPerWeek: 3, library: library)
        let skip = OnboardingDay1PreviewFactory.make(path: .skip, sessionsPerWeek: 3, library: library)
        let csvFallback = OnboardingDay1PreviewFactory.make(path: .csvImport, sessionsPerWeek: 3, library: library)
        #expect(explore.workoutName == "Full body")
        #expect(skip.workoutName == explore.workoutName)
        #expect(skip.exerciseNames == explore.exerciseNames)
        #expect(csvFallback.workoutName == "Full body")
        #expect(csvFallback.estimatedDurationMinutes == explore.estimatedDurationMinutes)

        let imported = OnboardingDay1PreviewFactory.make(
            path: .csvImport,
            sessionsPerWeek: 3,
            library: library,
            importedWorkoutName: "Imported Push",
            importedExerciseNames: ["Barbell Bench Press", "Pull-Up"]
        )
        #expect(imported.workoutName == "Imported Push")
        #expect(imported.exerciseNames == ["Barbell Bench Press", "Pull-Up"])
        #expect(imported.exerciseCount == 2)
        #expect(imported.estimatedDurationMinutes == HomeWorkoutFormatting.estimatedDurationMinutes(exerciseCount: 2))
    }

    @Test func startNowAndLater_handoffStateFollowsTheStartingPath() {
        let planStart = OnboardingDay1PreviewFactory.handoff(path: .planWeek, finish: .startNow)
        #expect(planStart.persistReadyWorkout)
        #expect(planStart.pinTodayOnHomeHero)
        #expect(planStart.startWorkoutImmediately)
        #expect(planStart.landsOnHome)

        let planLater = OnboardingDay1PreviewFactory.handoff(path: .planWeek, finish: .later)
        #expect(planLater.persistReadyWorkout)
        #expect(planLater.pinTodayOnHomeHero)
        #expect(!planLater.startWorkoutImmediately)
        #expect(planLater.landsOnHome)

        let logStart = OnboardingDay1PreviewFactory.handoff(path: .logWorkout, finish: .startNow)
        #expect(logStart.persistReadyWorkout)
        #expect(logStart.startWorkoutImmediately)

        for path in [OnboardingStartingPath.explore, .csvImport, .skip] {
            let later = OnboardingDay1PreviewFactory.handoff(path: path, finish: .later)
            #expect(!later.persistReadyWorkout)
            #expect(!later.pinTodayOnHomeHero)
            #expect(!later.startWorkoutImmediately)
            #expect(later.landsOnHome)
        }
    }

    @Test func limitations_adjustDay1PreviewAndStayNonMedical() {
        let shoulder = TrainingLimitation(region: .shoulder, side: .both, mode: .modifyCapLoad)
        let preview = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: library,
            limitations: [shoulder]
        )
        #expect(preview.limitationNote?.localizedCaseInsensitiveContains("Shoulder") == true)
        #expect(preview.limitationNote?.localizedCaseInsensitiveContains("not medical advice") == true)
        #expect(preview.limitationNote?.localizedCaseInsensitiveContains("diagnos") == false)
        #expect(preview.limitationNote?.localizedCaseInsensitiveContains("treat") == false)
        #expect(!preview.exercises.isEmpty)
        #expect(Set(preview.exercises.map(\.exerciseID)).count == preview.exercises.count)
        let unrestricted = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: library
        )
        #expect(preview.exerciseNames == unrestricted.exerciseNames)
    }

    @Test func avoidLimitation_swapsWithoutDroppingLaterPlannedExercises() {
        let unrestricted = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: library
        )
        let shoulder = TrainingLimitation(region: .shoulder, side: .both, mode: .avoid)
        let preview = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: library,
            limitations: [shoulder]
        )
        #expect(preview.exerciseCount == unrestricted.exerciseCount)
        #expect(Set(preview.exercises.map(\.exerciseID)).count == preview.exercises.count)
    }

    @Test func preferredWeekdays_openWeekendDaysForSixOrSevenSessions() {
        #expect(OnboardingDay1PreviewFactory.preferredWeekdays(for: 3).isEmpty)
        #expect(OnboardingDay1PreviewFactory.preferredWeekdays(for: 5).isEmpty)
        #expect(OnboardingDay1PreviewFactory.preferredWeekdays(for: 6) == [2, 3, 4, 5, 6, 7])
        #expect(OnboardingDay1PreviewFactory.preferredWeekdays(for: 7) == [1, 2, 3, 4, 5, 6, 7])

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1
        let engine = TrainingScheduleEngine(calendar: calendar)
        let saturday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26))!
        let sixDayProgram = TrainingProgramState(
            cycleEntries: [.workout(UUID())],
            sessionsPerWeek: 6,
            preferredWeekdays: OnboardingDay1PreviewFactory.preferredWeekdays(for: 6),
            anchorDayKey: TrainingProgramState.dayKey(for: saturday, calendar: calendar),
            cyclePhaseOffset: 0,
            skippedCycleTrainingDayKeys: [],
            dayOverrides: [:],
            weekOverrides: [:],
            frozenCalendarDays: [:]
        )
        #expect(engine.trainingDayKeysInWeek(containing: saturday, program: sixDayProgram).count == 6)
    }

    @Test func laterHandoff_materializesDay1OnHomeHeroSchedule() throws {
        let dm = try makeDataManager()
        let preview = OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: dm.globalExercises
        )
        let handoff = OnboardingDay1PreviewFactory.handoff(path: .planWeek, finish: .later)
        #expect(handoff.persistReadyWorkout)
        #expect(!handoff.startWorkoutImmediately)

        var ids: [UUID] = []
        for draft in preview.cycleWorkouts {
            let id = dm.createWorkout(name: dm.uniqueWorkoutName(draft.name))
            for exercise in draft.exercises {
                guard let libraryExercise = dm.globalExercises.first(where: { $0.id == exercise.exerciseID }),
                      let workout = dm.workout(id: id)
                else { continue }
                _ = dm.addExercise(
                    to: workout,
                    exercise: libraryExercise,
                    recommendedSets: exercise.sets,
                    recommendedReps: exercise.reps,
                    configurationFields: [],
                    recommendedConfigBySet: Array(repeating: [:], count: exercise.sets)
                )
            }
            ids.append(id)
        }
        let day1ID = try #require(ids.first)
        dm.applyTrainingProgramSuggestion(
            cycleWorkoutIds: ids,
            sessionsPerWeek: 3,
            preferredWeekdays: [],
            anchorDate: Date()
        )
        dm.setTrainingDayOverride(
            dayKey: TrainingProgramState.dayKey(for: Date()),
            intent: .workout,
            planRef: .workout(day1ID)
        )

        let day1 = try #require(dm.workout(id: day1ID))
        #expect(day1.name == "Push A" || day1.name.hasPrefix("Push A"))
        #expect(day1.exercises.count == preview.exerciseCount)
        let resolved = TrainingScheduleEngine().resolve(date: Date(), program: dm.trainingProgram)
        #expect(resolved == .workout(.workout(day1ID)))
        #expect(dm.userWorkouts.isEmpty == false)
    }

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }
}

@Suite("Onboarding nagging aches")
struct OnboardingAchesSelectionTests {
    @Test func skipping_createsNoLimitations() {
        let drafts = [OnboardingAcheDraft(region: .knee, side: .left)]
        let saved = OnboardingAchesLimitationFactory.limitations(from: drafts, skipping: true)
        #expect(saved.isEmpty)
    }

    @Test func selectingRegion_defaultsSideToBoth() {
        let drafts = OnboardingAchesLimitationFactory.toggling(region: .shoulder, in: [])
        #expect(drafts.count == 1)
        #expect(drafts[0].region == .shoulder)
        #expect(drafts[0].side == .both)

        let saved = OnboardingAchesLimitationFactory.limitations(from: drafts, skipping: false)
        #expect(saved.count == 1)
        #expect(saved[0].region == .shoulder)
        #expect(saved[0].side == .both)
        #expect(saved[0].mode == .modifyCapLoad)
        #expect(saved[0].status == .active)
        #expect(saved[0].canSave)
    }

    @Test func explicitSideOverride_isPreservedOnSave() {
        var drafts = OnboardingAchesLimitationFactory.toggling(region: .knee, in: [])
        drafts = OnboardingAchesLimitationFactory.settingSide(.left, for: .knee, in: drafts)
        #expect(drafts[0].side == .left)

        let saved = OnboardingAchesLimitationFactory.limitations(from: drafts, skipping: false)
        #expect(saved.count == 1)
        #expect(saved[0].region == .knee)
        #expect(saved[0].side == .left)
        #expect(saved[0].canSave)
    }

    @Test func saving_createsValidTrainingLimitationRecords() throws {
        var drafts = OnboardingAchesLimitationFactory.toggling(region: .shoulder, in: [])
        drafts = OnboardingAchesLimitationFactory.toggling(region: .lowerBack, in: drafts)
        drafts = OnboardingAchesLimitationFactory.settingSide(.right, for: .shoulder, in: drafts)

        let saved = OnboardingAchesLimitationFactory.limitations(from: drafts, skipping: false)
        #expect(saved.count == 2)
        #expect(saved.allSatisfy { $0.canSave })
        #expect(saved.allSatisfy { $0.status == .active })
        #expect(saved.contains { $0.region == .shoulder && $0.side == .right })
        #expect(saved.contains { $0.region == .lowerBack && $0.side == .both })

        let store = InMemoryLimitationStore()
        try store.save(saved)
        #expect(store.load().count == 2)
        #expect(LimitationActiveLookup.active(from: store).count == 2)
    }

    @Test func otherRegion_isExcludedFromFirstRunChips() {
        #expect(!OnboardingAchesLimitationFactory.selectableRegions.contains(.other))
        let drafts = OnboardingAchesLimitationFactory.toggling(region: .other, in: [])
        #expect(drafts.isEmpty)
    }

    @Test func achesCopy_staysNonMedicalFitnessGuidance() {
        #expect(OnboardingCopy.achesTitle == "Any nagging aches?")
        #expect(OnboardingCopy.achesDisclaimer.localizedCaseInsensitiveContains("not medical advice"))
        #expect(!OnboardingCopy.achesDisclaimer.localizedCaseInsensitiveContains("diagnos"))
        #expect(!OnboardingCopy.achesClinicianNotice.localizedCaseInsensitiveContains("treat"))
        #expect(OnboardingCopy.day1StartNow == "Start Now")
        #expect(OnboardingCopy.day1Later == "Later")
        #expect(OnboardingCopy.switchingAppsTitle == "Switching from Hevy, Strong, Fitbod…?")
    }
}
