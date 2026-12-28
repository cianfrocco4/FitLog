//
//  FitLogA11yID.swift
//  FitLog
//
//  Stable accessibility identifiers for XCUITest and Simulator exploration bots.
//  Keep in sync with docs/AUTOMATED_USER_TESTING.md and FitLogUITests.
//

enum FitLogA11yID {
    static let onboardingSwitchingApps = "onboarding.switchingApps"
    static let onboardingAches = "onboarding.aches"
    static let onboardingDay1 = "onboarding.day1"
    static let onboardingDay1StartNow = "onboarding.day1.startNow"
    static let onboardingDay1Later = "onboarding.day1.later"
    static let startWorkout = "fitlog.startWorkout"
    static let newWorkout = "fitlog.newWorkout"
    static let fromTemplate = "fitlog.fromTemplate"
    static let createWorkout = "fitlog.createWorkout"
    static let quickStartPushA = "fitlog.quickStart.pushA"
    static let coachLocalTip = "fitlog.coach.localTip"
    static let coachLocalTipCaption = "fitlog.coach.localTip.caption"
    static let coachPremiumUpgrade = "fitlog.coach.premiumUpgrade"
    static let coachPromptChips = "fitlog.coach.promptChips"
    static func coachPromptChip(_ id: String) -> String { "fitlog.coach.promptChip.\(id)" }
    static let coachAskCoach = "fitlog.coach.askCoach"
    static let coachWeeklyCheckIn = "fitlog.coach.weeklyCheckIn"
    static let coachWeeklyCheckInDismiss = "fitlog.coach.weeklyCheckIn.dismiss"
    static let coachWeeklyCheckInAskWeek = "fitlog.coach.weeklyCheckIn.askWeek"
    static func coachWeeklyCheckInProposal(_ id: String) -> String { "fitlog.coach.weeklyCheckIn.proposal.\(id)" }
    static func coachWeeklyCheckInApply(_ id: String) -> String { "fitlog.coach.weeklyCheckIn.apply.\(id)" }
    static let completionAskCoach = "fitlog.completion.askCoach"
    static let exerciseAskCoach = "fitlog.history.exercise.askCoach"
    static let inSessionCoachSheet = "fitlog.workout.coach.sheet"
    static let inSessionCoachChips = "fitlog.workout.coach.chips"
    static let inSessionCoachActionCard = "fitlog.workout.coach.actionCard"
    static let inSessionCoachApply = "fitlog.workout.coach.apply"
    static func inSessionCoachChip(_ id: String) -> String { "fitlog.workout.coach.chip.\(id)" }
    static let homeAskCoach = "fitlog.home.askCoach"
    static func startLibrary(_ name: String) -> String { "fitlog.startLibrary.\(name)" }
    static let completionImageShare = "fitlog.completion.imageShare"
    static let completionSessionWinHero = "fitlog.completion.sessionWinHero"
    static let dataSwitchToCarbide = "fitlog.data.switchToCarbide"
    static let byoaiExportRow = "fitlog.data.byoaiExport"
    static let byoaiExportSheet = "fitlog.data.byoaiExport.sheet"
    static let byoaiExportCopy = "fitlog.data.byoaiExport.copy"
    static let byoaiExportShare = "fitlog.data.byoaiExport.share"
    static let byoaiExportPreview = "fitlog.data.byoaiExport.preview"
    static let byoaiExportEstimate = "fitlog.data.byoaiExport.estimate"
    static let byoaiExportEmptyState = "fitlog.data.byoaiExport.empty"
    static let byoaiExportLimitationsToggle = "fitlog.data.byoaiExport.limitations"
    static let dataBackupFreshness = "fitlog.data.backupFreshness"
    static let importCelebrationSheet = "fitlog.data.importCelebration"
    static let importCelebrationHero = "fitlog.data.importCelebration.hero"
    static let importCelebrationUndo = "fitlog.data.importCelebration.undo"
    static let completionShareWin = "fitlog.completion.shareWin"
    static let prDismiss = "fitlog.pr.dismiss"
    static let sharePreview = "fitlog.share.preview"
    static let shareCard = "fitlog.share.card"
    static let shareClose = "fitlog.share.close"
    static let shareSend = "fitlog.share.send"
    static let shareVariantSummary = "fitlog.share.variant.summary"
    static let shareVariantPR = "fitlog.share.variant.pr"
    static let shareVariantMilestone = "fitlog.share.variant.milestone"
    static let shareFormatStory = "fitlog.share.format.story"
    static let shareFormatPost = "fitlog.share.format.post"
    static let shareFormatSquare = "fitlog.share.format.square"
    static let shareReadiness = "fitlog.share.readiness"
    static let shareTransparentBackground = "fitlog.share.transparent"
    static let reviewPrompt = "fitlog.review.prompt"
    static let homePremiumCard = "fitlog.home.premiumCard"
    static let restTimerDontInterruptAudio = "fitlog.restTimer.dontInterruptAudio"
    static let restTimerHapticsOnly = "fitlog.restTimer.hapticsOnly"
    static let restTimerAlertCaption = "fitlog.restTimer.alertCaption"
    static let homePremiumUpgrade = "fitlog.home.premiumUpgrade"
    static let homeTodayHero = "fitlog.home.todayHero"
    static let homeTodayStart = "fitlog.home.todayStart"
    static let homeTodayOverflow = "fitlog.home.todayOverflow"
    static let homeWorkoutSearch = "fitlog.home.workoutSearch"
    static let homeWorkoutEmptySearch = "fitlog.home.workoutEmptySearch"
    static let homeWorkoutsSeeAll = "fitlog.home.workoutsSeeAll"
    static let homeContextualBanner = "fitlog.home.contextualBanner"
    static let homeWeeklyRhythmStrip = "fitlog.home.weeklyRhythm"
    static let homeAthleteStatusPill = "fitlog.home.athleteStatus"
    static let moreAthleteStatusRow = "fitlog.more.athleteStatus"
    static let athleteStatusSheet = "fitlog.athleteStatus.sheet"
    static let trainingLimitationsView = "fitlog.limitations.view"
    static let limitationAffectedPreview = "fitlog.limitations.affectedPreview"
    static let easeBackInOfferSheet = "fitlog.easeBackIn.offer"
    static let easeBackInActiveBanner = "fitlog.easeBackIn.banner"
    static let trainingPresetsView = "fitlog.trainingPresets.view"
    static let trainingPresetsSection = "fitlog.trainingPresets.section"
    static let trainingPresetsDisclaimer = "fitlog.trainingPresets.disclaimer"
    static let trainingPresetGuardrailCue = "fitlog.trainingPresets.guardrail"
    static let moreTrainingPresetsRow = "fitlog.more.trainingPresets"

    static func trainingPresetOption(_ rawValue: String) -> String {
        "fitlog.trainingPresets.option.\(rawValue)"
    }
    static let exerciseSkipReasonSheet = "fitlog.workout.skipReason"
    static let homeConsistencyLockPrompt = "fitlog.home.consistencyLockPrompt"
    static let homeReadinessHero = "fitlog.home.readinessHero"
    static let homeReadinessAdjustedPill = "fitlog.home.readinessAdjustedPill"
    static let homeReadinessWhySheet = "fitlog.home.readinessWhySheet"
    static let homeProgressRow = "fitlog.home.progressRow"
    static let homeProgramRow = "fitlog.home.programRow"
    static let homeCardioRow = "fitlog.home.cardioRow"
    static let homeLimitationRow = "fitlog.home.limitationRow"
    static let planPremiumUpgrade = "fitlog.plan.premiumUpgrade"
    static let planSegment = "fitlog.plan.segment"
    static let planWeekList = "fitlog.plan.weekList"
    static let planMonthDrawer = "fitlog.plan.monthDrawer"
    static let planProgramsList = "fitlog.plan.programsList"
    static let planWeeklySets = "fitlog.plan.weeklySets"
    static let planRescheduleUndo = "fitlog.plan.rescheduleUndo"
    static let historyTimeframe30D = "fitlog.history.timeframe.30d"
    static let historyTimeframe3M = "fitlog.history.timeframe.3m"
    static let historyTimeframe1Y = "fitlog.history.timeframe.1y"
    static let historyTimeframeAll = "fitlog.history.timeframe.all"
    static let historyOverviewPremiumUpsell = "fitlog.history.overview.premiumUpsell"
    static let historyHeroLowData = "fitlog.history.hero.lowData"
    static let historyHeroChart = "fitlog.history.hero.chart"
    static let historyHeroReadout = "fitlog.history.hero.readout"
    static let historyExerciseChart = "fitlog.history.exercise.chart"
    static let historyProgressPersonalRecords = "fitlog.history.progress.personalRecords"
    static let historyWeeklyRecap = "fitlog.history.weeklyRecap"
    static let weeklyRecapSheet = "fitlog.weeklyRecap.sheet"
    static let weeklyRecapShare = "fitlog.weeklyRecap.share"
    static let weeklyRecapSharePreview = "fitlog.weeklyRecap.share.preview"
    static let weeklyRecapShareCard = "fitlog.weeklyRecap.share.card"
    static let weeklyRecapShareSend = "fitlog.weeklyRecap.share.send"
    static let weeklyRecapShareQR = "fitlog.weeklyRecap.share.qr"
    static let weeklyRecapBanner = "fitlog.home.weeklyRecap"
    static let weeklyRecapBannerDismiss = "fitlog.home.weeklyRecap.dismiss"
    static let historyProgressBodyMeasurements = "fitlog.history.progress.bodyMeasurements"
    static let historyProgressProgressPhotos = "fitlog.history.progress.progressPhotos"
    static func previousSetColumn(setNumber: Int) -> String {
        PreviousSetColumnAccessibility.identifier(setNumber: setNumber)
    }
    static let activeWorkoutHeader = "fitlog.workout.header"
    static let activeWorkoutExercisePillStrip = "fitlog.workout.exercisePillStrip"
    static let activeWorkoutSkipRest = "fitlog.workout.skipRest"
    static let activeWorkoutFinish = "fitlog.workout.finish"
    static let activeWorkoutOverflow = "fitlog.workout.overflow"
    static let activeWorkoutExerciseOverflow = "fitlog.workout.exercise.overflow"
    static let inlineCompleteSet = "fitlog.workout.inline.complete"
    static let inlineTimeSetTimer = "fitlog.workout.inline.timeTimer"
    static let emptySessionAddExercise = "fitlog.workout.empty.addExercise"
    static let inlineTargetCue = "fitlog.workout.inline.targetCue"
    static let inlineWeightMinusLarge = "fitlog.workout.inline.weight.minusLarge"
    static let inlineWeightMinusSmall = "fitlog.workout.inline.weight.minusSmall"
    static let inlineWeightPlusSmall = "fitlog.workout.inline.weight.plusSmall"
    static let inlineWeightPlusLarge = "fitlog.workout.inline.weight.plusLarge"
    static let inlineRepsMinus = "fitlog.workout.inline.reps.minus"
    static let inlineRepsPlus = "fitlog.workout.inline.reps.plus"
    static func inlineSetTypeBadge(setNumber: Int) -> String {
        "fitlog.workout.inline.setType.\(setNumber)"
    }
    static func inlineUnilateralWeightMinus(side: String) -> String {
        "fitlog.workout.inline.\(side).weight.minus"
    }
    static func inlineUnilateralWeightPlus(side: String) -> String {
        "fitlog.workout.inline.\(side).weight.plus"
    }
    static func inlineUnilateralRepsMinus(side: String) -> String {
        "fitlog.workout.inline.\(side).reps.minus"
    }
    static func inlineUnilateralRepsPlus(side: String) -> String {
        "fitlog.workout.inline.\(side).reps.plus"
    }
    static func equipmentChip(_ chip: ExerciseEquipmentChip) -> String {
        chip.accessibilityIdentifier
    }
}
