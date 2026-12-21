//
//  ProgramBuilderValidationTests.swift
//  FitLogTests
//

import XCTest
@testable import FitLog

final class ProgramBuilderValidationTests: XCTestCase {
    func testEmptyNameBlocksSave() {
        let day = SplitBuilderEditableDay(name: "Push", focus: "", slots: [
            SplitBuilderEditableSlot(label: "Bench", targetMuscleNames: ["chest"], sets: 3, reps: "8", suggestedExerciseName: "Bench", suggestedExerciseOverrideId: UUID()),
        ])
        let program = DynamicProgram(
            name: "OK",
            blocks: [
                ProgramBlock(
                    name: "B1",
                    focus: BlockFocus(kind: .general, emphasisLabel: ""),
                    durationWeeks: 4,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Push", focus: "", slots: day.slots)],
                    progressionStrategy: .doubleProgression
                ),
            ],
            defaultSessionsPerWeek: 4,
            preferredWeekdays: [],
            busyDayPolicy: .skip
        )
        let r = ProgramValidationResult.evaluate(
            programName: "   ",
            program: program,
            perBlockEditableDays: [[day]],
            balanceWarnings: []
        )
        XCTAssertFalse(r.canSaveToPlan)
        XCTAssertTrue(r.blockingIssues.contains(where: { $0.localizedCaseInsensitiveContains("program name") }))
    }

    func testEmptySlotsBlockSave() {
        let emptyDay = SplitBuilderEditableDay(name: "Legs", focus: "", slots: [])
        let program = DynamicProgram(
            name: "Leg block",
            blocks: [
                ProgramBlock(
                    name: "B1",
                    focus: BlockFocus(kind: .general, emphasisLabel: ""),
                    durationWeeks: 2,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Legs", focus: "", slots: [])],
                    progressionStrategy: .doubleProgression
                ),
            ],
            defaultSessionsPerWeek: 3,
            preferredWeekdays: [],
            busyDayPolicy: .skip
        )
        let r = ProgramValidationResult.evaluate(
            programName: "Leg block",
            program: program,
            perBlockEditableDays: [[emptyDay]],
            balanceWarnings: [],
            isManualMode: false
        )
        XCTAssertFalse(r.canSaveToPlan)
        XCTAssertTrue(r.blockingIssues.contains(where: { $0.contains("no exercise slots") }))
    }

    func testEmptySlotsAreWarningsInManualMode() {
        let emptyDay = SplitBuilderEditableDay(name: "Legs", focus: "", slots: [])
        let program = DynamicProgram(
            name: "Leg block",
            blocks: [
                ProgramBlock(
                    name: "B1",
                    focus: BlockFocus(kind: .general, emphasisLabel: ""),
                    durationWeeks: 2,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Legs", focus: "", slots: [])],
                    progressionStrategy: .doubleProgression
                ),
            ],
            defaultSessionsPerWeek: 3,
            preferredWeekdays: [],
            busyDayPolicy: .skip
        )
        let r = ProgramValidationResult.evaluate(
            programName: "Leg block",
            program: program,
            perBlockEditableDays: [[emptyDay]],
            balanceWarnings: [],
            isManualMode: true
        )
        XCTAssertTrue(r.canSaveToPlan)
        XCTAssertTrue(r.warningIssues.contains(where: { $0.contains("no exercise slots") }))
        XCTAssertFalse(r.blockingIssues.contains(where: { $0.contains("no exercise slots") }))
    }

    func testValidProgramPassesBlocking() {
        let slot = SplitBuilderEditableSlot(
            label: "Squat",
            targetMuscleNames: [MuscleGroup.quads.rawValue],
            sets: 4,
            reps: "5",
            suggestedExerciseName: "Squat",
            suggestedExerciseOverrideId: UUID()
        )
        let day = SplitBuilderEditableDay(name: "Leg", focus: "", slots: [slot])
        let program = DynamicProgram(
            name: "Strength meso",
            blocks: [
                ProgramBlock(
                    name: "B1",
                    focus: BlockFocus(kind: .strength, emphasisLabel: ""),
                    durationWeeks: 4,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Leg", focus: "", slots: [slot])],
                    progressionStrategy: .linear
                ),
            ],
            defaultSessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            busyDayPolicy: .compress
        )
        let r = ProgramValidationResult.evaluate(
            programName: "Strength meso",
            program: program,
            perBlockEditableDays: [[day]],
            balanceWarnings: []
        )
        XCTAssertTrue(r.canSaveToPlan)
    }

    func testBalanceWarningIdsRemainDistinctAcrossDays() {
        let a = SplitProposalProgramWarning(
            severity: .note,
            message: "Thin day",
            dayIndex: 0,
            suggestion: .openDay(0)
        )
        let b = SplitProposalProgramWarning(
            severity: .note,
            message: "Thin day",
            dayIndex: 1,
            suggestion: .openDay(1)
        )
        XCTAssertNotEqual(a.id, b.id)

        let days = [
            SplitProposalProgramAnalyzer.DayInput(
                name: "Push",
                focus: "",
                slots: [
                    .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4),
                    .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 3),
                    .init(label: "Fly", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 3),
                ]
            ),
            SplitProposalProgramAnalyzer.DayInput(
                name: "Pull",
                focus: "",
                slots: [
                    .init(label: "Row", targetMuscleNames: [MuscleGroup.lats.rawValue], sets: 1),
                ]
            ),
        ]
        let stats = SplitProposalProgramAnalyzer.stats(for: days)
        let warnings = SplitProposalProgramAnalyzer.warnings(
            stats: stats,
            days: days,
            context: .init(sessionDurationMinutes: 60)
        )
        XCTAssertTrue(warnings.contains(where: { $0.dayIndex != nil || $0.suggestion != nil }))
    }

    func testBalanceWarningsAreNotDuplicatedInValidationWarningIssues() {
        let slot = SplitBuilderEditableSlot(
            label: "Squat",
            targetMuscleNames: [MuscleGroup.quads.rawValue],
            sets: 3,
            reps: "8",
            suggestedExerciseName: "Squat",
            suggestedExerciseOverrideId: UUID()
        )
        let day = SplitBuilderEditableDay(name: "Leg", focus: "", slots: [slot])
        let program = DynamicProgram(
            name: "Strength meso",
            blocks: [
                ProgramBlock(
                    name: "B1",
                    focus: BlockFocus(kind: .strength, emphasisLabel: ""),
                    durationWeeks: 4,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Leg", focus: "", slots: [slot])],
                    progressionStrategy: .linear
                ),
            ],
            defaultSessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            busyDayPolicy: .compress
        )
        let balance = SplitProposalProgramWarning(
            severity: .note,
            message: "Weekly set count is on the low side (3). Fine for maintenance or busy weeks — bump volume if you’re prioritizing growth.",
            suggestion: .raiseWeeklyVolume(targetHardSets: 45)
        )
        let r = ProgramValidationResult.evaluate(
            programName: "Strength meso",
            program: program,
            perBlockEditableDays: [[day]],
            balanceWarnings: [balance]
        )
        XCTAssertFalse(r.warningIssues.contains(where: { $0.contains("Weekly set count") }))
        XCTAssertFalse(r.warningIssues.contains(where: { $0.contains("deload") }))
    }

    func testLowVolumeWarningCarriesRaiseVolumeSuggestion() {
        let days = [
            SplitProposalProgramAnalyzer.DayInput(
                name: "Full",
                focus: "",
                slots: [
                    .init(label: "Squat", targetMuscleNames: [MuscleGroup.quads.rawValue], sets: 3),
                    .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 3),
                    .init(label: "Row", targetMuscleNames: [MuscleGroup.lats.rawValue], sets: 3),
                ]
            ),
        ]
        let stats = SplitProposalProgramAnalyzer.stats(for: days)
        XCTAssertLessThan(stats.totalHardSetsPerWeek, 45)
        let warnings = SplitProposalProgramAnalyzer.warnings(stats: stats, days: days, context: .init())
        let lowVolume = warnings.first(where: { $0.message.contains("low side") })
        XCTAssertNotNil(lowVolume)
        guard case .raiseWeeklyVolume(let target)? = lowVolume?.suggestion else {
            return XCTFail("Expected raiseWeeklyVolume suggestion")
        }
        XCTAssertEqual(target, 45)
    }

    func testBlockSummaryStrengthSetsExcludeWarmUps() {
        let block = ProgramBlock(
            name: "B1",
            focus: BlockFocus(kind: .hypertrophy, emphasisLabel: ""),
            durationWeeks: 4,
            weeklyTemplates: [
                BlockWeeklyTemplate(
                    dayName: "Push",
                    focus: "",
                    slots: [
                        SplitBuilderEditableSlot(
                            label: "Warm",
                            targetMuscleNames: [],
                            sets: 2,
                            reps: "10",
                            isWarmUp: true
                        ),
                        SplitBuilderEditableSlot(
                            label: "Bench",
                            targetMuscleNames: [MuscleGroup.chest.rawValue],
                            sets: 4,
                            reps: "8"
                        ),
                    ]
                ),
            ]
        )
        let stats = ProgramBlockSummarySupport.stats(for: block)
        XCTAssertEqual(stats.strengthSetCount, 4)
    }

    func testSavedAlertDoneDismissesFullBuilderWithoutSwitchingTabs() {
        var selectedPlan = false
        var dismissed = false
        ProgramBuilderSavedAlertAction.perform(
            viewPlan: false,
            selectPlanTab: { selectedPlan = true },
            dismissBuilder: { dismissed = true }
        )
        XCTAssertFalse(selectedPlan)
        XCTAssertTrue(dismissed)
    }

    func testSavedAlertViewPlanSwitchesTabAndDismissesFullBuilder() {
        var selectedPlan = false
        var dismissed = false
        ProgramBuilderSavedAlertAction.perform(
            viewPlan: true,
            selectPlanTab: { selectedPlan = true },
            dismissBuilder: { dismissed = true }
        )
        XCTAssertTrue(selectedPlan)
        XCTAssertTrue(dismissed)
    }

    // MARK: - Review program parity, rotation labels, pluralization

    func testSlotsLabelPluralization() {
        XCTAssertEqual(0.slotsLabel, "0 slots")
        XCTAssertEqual(1.slotsLabel, "1 slot")
        XCTAssertEqual(2.slotsLabel, "2 slots")
    }

    func testRotationScheduleLabelWeeklyRepeatingAndRolling() {
        XCTAssertEqual(
            RotationScheduleLabel.cadencePhrase(templateCount: 4, sessionsPerWeek: 4),
            "Same workouts each week"
        )
        XCTAssertEqual(
            RotationScheduleLabel.cadencePhrase(templateCount: 6, sessionsPerWeek: 4),
            "Rolling 6-workout rotation · 4 days/week"
        )
        XCTAssertEqual(
            RotationScheduleLabel.cadencePhrase(templateCount: 1, sessionsPerWeek: 3),
            "1 workout repeated across 3 sessions/week"
        )
        XCTAssertEqual(
            RotationScheduleLabel.cadencePhrase(templateCount: 6, sessionsPerWeek: 6),
            "Same workouts each week"
        )
        XCTAssertEqual(
            RotationScheduleLabel.heading(templateCount: 6, sessionsPerWeek: 4),
            "Rotation"
        )
        XCTAssertEqual(
            RotationScheduleLabel.heading(templateCount: 4, sessionsPerWeek: 4),
            "Weekly rotation"
        )
        XCTAssertEqual(
            RotationScheduleLabel.text(templateCount: 4, sessionsPerWeek: 4, progression: "double progression"),
            "Same workouts each week · double progression"
        )
    }

    func testAnalyzerExemptsConditioningDaysAndIgnoresCardioFinishersWhenCrowded() {
        let hiit = SplitProposalProgramAnalyzer.DayInput(
            name: "HIIT",
            focus: "Conditioning",
            slots: [
                .init(label: "Intervals", targetMuscleNames: [MuscleGroup.other.rawValue], sets: 1, isCardio: true)
            ]
        )
        let upper = SplitProposalProgramAnalyzer.DayInput(
            name: "Upper A",
            focus: "Push / pull",
            slots: [
                .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4),
                .init(label: "Row", targetMuscleNames: [MuscleGroup.upperBack.rawValue], sets: 4),
                .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 3),
                .init(label: "Pulldown", targetMuscleNames: [MuscleGroup.lats.rawValue], sets: 3),
                .init(label: "Raise", targetMuscleNames: [MuscleGroup.sideDelts.rawValue], sets: 3),
                .init(label: "Finisher", targetMuscleNames: [MuscleGroup.other.rawValue], sets: 1, isCardio: true)
            ]
        )
        let days = [upper, hiit]
        let stats = SplitProposalProgramAnalyzer.stats(for: days)
        let warnings = SplitProposalProgramAnalyzer.warnings(
            stats: stats,
            days: days,
            context: .init(sessionDurationMinutes: 45)
        )
        XCTAssertFalse(warnings.contains { $0.message.contains("HIIT") && $0.message.contains("fewer than 3 slots") })
        XCTAssertFalse(warnings.contains { $0.message.contains("Upper A") && $0.message.localizedCaseInsensitiveContains("crowded") })
        XCTAssertFalse(SplitProposalProgramAnalyzer.isCrowded(upper, sessionDurationMinutes: 45))
        XCTAssertFalse(SplitProposalProgramAnalyzer.isThinStrengthDay(hiit))
    }

    func testAnalyzerStillWarnsWhenUserEditsStrengthDayDownToTwoSlots() {
        let days = [
            SplitProposalProgramAnalyzer.DayInput(
                name: "Push",
                focus: "Chest",
                slots: [
                    .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4),
                    .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 3)
                ]
            )
        ]
        let stats = SplitProposalProgramAnalyzer.stats(for: days)
        let warnings = SplitProposalProgramAnalyzer.warnings(stats: stats, days: days, context: .init())
        XCTAssertTrue(warnings.contains { $0.message.contains("fewer than 3 slots") })
        XCTAssertTrue(SplitProposalProgramAnalyzer.isThinStrengthDay(days[0]))
    }

    func testConditioningNameTokensDoNotExemptStrengthDays() {
        let day = SplitProposalProgramAnalyzer.DayInput(
            name: "Tempo Push",
            focus: "Intervals and chest",
            slots: [
                .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4),
                .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 3)
            ]
        )
        XCTAssertFalse(day.isConditioningDay)
        XCTAssertTrue(SplitProposalProgramAnalyzer.isThinStrengthDay(day))
        let warnings = SplitProposalProgramAnalyzer.warnings(
            stats: SplitProposalProgramAnalyzer.stats(for: [day]),
            days: [day],
            context: .init()
        )
        XCTAssertTrue(warnings.contains { $0.message.contains("fewer than 3 slots") })
    }

    func testNormalizerReducesCompoundSetsWhenDayIsOverSetBudget() {
        let template = BlockWeeklyTemplate(
            dayName: "Upper A",
            focus: "Upper",
            slots: [
                .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 5, reps: "6", suggestedExerciseName: "Barbell Bench Press"),
                .init(label: "Row", targetMuscleNames: [MuscleGroup.upperBack.rawValue], sets: 5, reps: "6", suggestedExerciseName: "Bent-Over Barbell Row"),
                .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 5, reps: "6", suggestedExerciseName: "Overhead Barbell Press"),
                .init(label: "Pulldown", targetMuscleNames: [MuscleGroup.lats.rawValue], sets: 5, reps: "8", suggestedExerciseName: "Lat Pulldown (Wide Grip)"),
                .init(label: "Incline", targetMuscleNames: [MuscleGroup.upperChest.rawValue], sets: 5, reps: "8", suggestedExerciseName: "Incline Dumbbell Press")
            ]
        )
        XCTAssertEqual(template.slots.reduce(0) { $0 + $1.sets }, 25)
        let result = GeneratedProgramNormalizer.normalize(
            templates: [template],
            input: .init(sessionDurationMinutes: 45, library: StrengthExerciseSeed.allExercises())
        )
        let days = GeneratedProgramNormalizer.analyzerDays(from: result.templates)
        XCTAssertLessThanOrEqual(days[0].strengthSlots.reduce(0) { $0 + $1.sets }, 20)
        XCTAssertTrue(
            GeneratedProgramNormalizer.crowdedOrThinWarnings(days: days, sessionDurationMinutes: 45).isEmpty
        )
        XCTAssertEqual(result.templates[0].slots.first?.label, "Bench")
    }

    func testNormalizerTrimsSixStrengthSlotsAt45MinutesAndKeepsFirstCompound() {
        let slots: [SplitBuilderEditableSlot] = [
            .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4, reps: "6-8", suggestedExerciseName: "Barbell Bench Press"),
            .init(label: "Row", targetMuscleNames: [MuscleGroup.upperBack.rawValue], sets: 4, reps: "8-12", suggestedExerciseName: "Bent-Over Barbell Row"),
            .init(label: "OHP", targetMuscleNames: [MuscleGroup.frontDelts.rawValue], sets: 3, reps: "8-12", suggestedExerciseName: "Overhead Barbell Press"),
            .init(label: "Pulldown", targetMuscleNames: [MuscleGroup.lats.rawValue], sets: 3, reps: "8-12", suggestedExerciseName: "Lat Pulldown (Wide Grip)"),
            .init(label: "Fly", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 3, reps: "12", suggestedExerciseName: "Dumbbell Flies"),
            .init(label: "Curl", targetMuscleNames: [MuscleGroup.biceps.rawValue], sets: 3, reps: "12", suggestedExerciseName: "Barbell Bicep Curl"),
            CardioProgramTemplates.finisherSlot(library: [])
        ]
        let template = BlockWeeklyTemplate(dayName: "Upper A", focus: "Upper", slots: slots)
        let result = GeneratedProgramNormalizer.normalize(
            templates: [template],
            input: .init(sessionDurationMinutes: 45, library: StrengthExerciseSeed.allExercises())
        )
        let strength = result.templates[0].slots.filter { $0.modality != .cardio }
        XCTAssertLessThanOrEqual(strength.count, 5)
        XCTAssertEqual(strength.first?.label, "Bench")
        XCTAssertTrue(result.templates[0].slots.contains { $0.modality == .cardio })
        let days = GeneratedProgramNormalizer.analyzerDays(from: result.templates)
        XCTAssertTrue(
            GeneratedProgramNormalizer.crowdedOrThinWarnings(days: days, sessionDurationMinutes: 45).isEmpty
        )
    }

    func testNormalizerFillsThinStrengthDayAndLeavesHIITAlone() {
        let thin = BlockWeeklyTemplate(
            dayName: "Push",
            focus: "Chest",
            slots: [
                .init(label: "Bench", targetMuscleNames: [MuscleGroup.chest.rawValue], sets: 4, reps: "8", suggestedExerciseName: "Barbell Bench Press")
            ]
        )
        let hiit = CardioProgramTemplates.dedicatedCardioDay(library: [], index: 0)
        let result = GeneratedProgramNormalizer.normalize(
            templates: [thin, hiit],
            input: .init(sessionDurationMinutes: 45, library: StrengthExerciseSeed.allExercises())
        )
        let push = result.templates.first { $0.dayName == "Push" }
        XCTAssertGreaterThanOrEqual(push?.slots.filter { $0.modality != .cardio }.count ?? 0, 3)
        let conditioning = result.templates.first { $0.slots.allSatisfy { $0.modality == .cardio } }
        XCTAssertEqual(conditioning?.slots.count, 1)
        let days = GeneratedProgramNormalizer.analyzerDays(from: result.templates)
        XCTAssertFalse(days.contains { SplitProposalProgramAnalyzer.isThinStrengthDay($0) && $0.isConditioningDay })
        XCTAssertTrue(
            GeneratedProgramNormalizer.crowdedOrThinWarnings(days: days, sessionDurationMinutes: 45).isEmpty
        )
    }

    func testNormalizerIsDeterministicIdempotentAndKeepsSquatPattern() {
        let legs = BlockWeeklyTemplate(
            dayName: "Legs",
            focus: "Lower",
            slots: [
                .init(label: "Squat", targetMuscleNames: [MuscleGroup.quads.rawValue], sets: 4, reps: "6", suggestedExerciseName: "Back Squat (High Bar)"),
                .init(label: "Press", targetMuscleNames: [MuscleGroup.quads.rawValue], sets: 3, reps: "10", suggestedExerciseName: "Leg Press"),
                .init(label: "Extension", targetMuscleNames: [MuscleGroup.quads.rawValue], sets: 3, reps: "12", suggestedExerciseName: "Leg Extension"),
                .init(label: "Curl", targetMuscleNames: [MuscleGroup.hamstrings.rawValue], sets: 3, reps: "12", suggestedExerciseName: "Lying Leg Curl"),
                .init(label: "Calf", targetMuscleNames: [MuscleGroup.calves.rawValue], sets: 3, reps: "12", suggestedExerciseName: "Standing Calf Raise"),
                .init(label: "Lunge", targetMuscleNames: [MuscleGroup.quads.rawValue], sets: 3, reps: "10", suggestedExerciseName: "Walking Lunges")
            ]
        )
        let input = GeneratedProgramNormalizer.Input(
            sessionDurationMinutes: 45,
            library: StrengthExerciseSeed.allExercises()
        )
        let first = GeneratedProgramNormalizer.normalize(templates: [legs], input: input)
        let second = GeneratedProgramNormalizer.normalize(templates: first.templates, input: input)
        XCTAssertEqual(first.templates.map(\.dayName), second.templates.map(\.dayName))
        XCTAssertEqual(
            first.templates[0].slots.map { "\($0.label)|\($0.sets)|\($0.modality.rawValue)" },
            second.templates[0].slots.map { "\($0.label)|\($0.sets)|\($0.modality.rawValue)" }
        )
        XCTAssertTrue(first.templates[0].slots.contains { $0.label == "Squat" || ($0.suggestedExerciseName ?? "").localizedCaseInsensitiveContains("squat") })
        let again = GeneratedProgramNormalizer.normalize(templates: [legs], input: input)
        XCTAssertEqual(
            first.templates[0].slots.map { "\($0.label)|\($0.sets)" },
            again.templates[0].slots.map { "\($0.label)|\($0.sets)" }
        )
    }

    func testFreshGuidedCoachLocalPlansHaveZeroSelfInflictedWarnings() {
        let library = StrengthExerciseSeed.allExercises() + CardioExerciseSeed.allExercises()
        let goals: [CoachGoalPick] = [.buildMuscle, .strength, .fatLoss, .general]
        let daysOptions = [3, 4, 5, 6]
        let minutesOptions = [45, 60]
        let cardioOptions: [CardioProgramPreference?] = [nil, .postWorkout, .dedicatedDays, .mixed]

        for goal in goals {
            for days in daysOptions {
                for minutes in minutesOptions {
                    for cardio in cardioOptions {
                        var intake = CoachIntakeSnapshot(
                            primaryGoal: goal.rawValue,
                            experienceLevel: CoachExperiencePick.intermediate.rawValue,
                            sessionsPerWeek: days,
                            sessionDurationMinutes: minutes
                        )
                        intake.cardioFollowUpPreference = cardio
                        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
                        var request = blueprint.toGenerationRequest()
                        if cardio == CardioProgramPreference.none {
                            request.splitInput.cardioPreference = CardioProgramPreference.none.rawValue
                        }
                        let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: request.splitInput, library: library)
                        let program = DynamicProgramMapper.singleBlock(from: proposal, request: request, library: library)
                        XCTAssertEqual(
                            program.blocks[0].weeklyTemplates.count,
                            program.defaultSessionsPerWeek,
                            "Expected weekly template count to match sessions for \(goal) / \(days)d / \(minutes)m / \(String(describing: cardio))"
                        )
                        let analyzerDays = GeneratedProgramNormalizer.analyzerDays(from: program.blocks[0].weeklyTemplates)
                        let stats = SplitProposalProgramAnalyzer.stats(for: analyzerDays)
                        let warnings = SplitProposalProgramAnalyzer.warnings(
                            stats: stats,
                            days: analyzerDays,
                            context: .init(
                                primaryGoal: request.splitInput.primaryGoal,
                                experienceLevel: request.splitInput.experienceLevel,
                                sessionDurationMinutes: request.splitInput.sessionDurationMinutes,
                                variationMode: request.splitInput.variationMode,
                                sessionsPerWeek: program.defaultSessionsPerWeek,
                                desiredRotationLength: request.splitInput.desiredWorkoutRotationLength,
                                splitPreference: request.splitInput.splitPreference
                            )
                        )
                        XCTAssertTrue(
                            warnings.isEmpty,
                            "Self-inflicted warnings for \(goal.rawValue) \(days)d \(minutes)m cardio=\(String(describing: cardio)): \(warnings.map(\.message))"
                        )
                    }
                }
            }
        }
    }

    func testFreshPlanMatrixIncludesThirtyAndSeventyFiveMinuteSessions() {
        let library = StrengthExerciseSeed.allExercises() + CardioExerciseSeed.allExercises()
        for minutes in [30, 75] {
            let intake = CoachIntakeSnapshot(
                primaryGoal: CoachGoalPick.fatLoss.rawValue,
                experienceLevel: CoachExperiencePick.intermediate.rawValue,
                sessionsPerWeek: 4,
                sessionDurationMinutes: minutes
            )
            let request = CoachRecommendationEngine.buildBlueprint(from: intake).toGenerationRequest()
            let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: request.splitInput, library: library)
            let program = DynamicProgramMapper.singleBlock(from: proposal, request: request, library: library)
            let days = GeneratedProgramNormalizer.analyzerDays(from: program.blocks[0].weeklyTemplates)
            let warnings = SplitProposalProgramAnalyzer.warnings(
                stats: SplitProposalProgramAnalyzer.stats(for: days),
                days: days,
                context: .init(
                    primaryGoal: request.splitInput.primaryGoal,
                    experienceLevel: request.splitInput.experienceLevel,
                    sessionDurationMinutes: minutes,
                    variationMode: request.splitInput.variationMode,
                    sessionsPerWeek: program.defaultSessionsPerWeek,
                    desiredRotationLength: request.splitInput.desiredWorkoutRotationLength,
                    splitPreference: request.splitInput.splitPreference
                )
            )
            XCTAssertTrue(warnings.isEmpty, "Warnings at \(minutes) min: \(warnings.map(\.message))")
        }
    }
}
