//
//  UserPreferences.swift
//  FitLog
//
//  App-wide UI preferences (weight units, onboarding, first-run guidance).
//

import Foundation
import Combine

enum WeightDisplayUnit: String, CaseIterable, Identifiable, Sendable {
    case pounds
    case kilograms

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .pounds: return "lb"
        case .kilograms: return "kg"
        }
    }
}

enum WeightStoreConversion {
    /// Storage and analytics use pounds; display may use kg.
    static let poundsPerKilogram = 2.2046226218

    static func displayValue(storedPounds: Double, unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return storedPounds
        case .kilograms: return storedPounds / poundsPerKilogram
        }
    }

    static func storedPounds(displayValue: Double, unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return displayValue
        case .kilograms: return displayValue * poundsPerKilogram
        }
    }

    /// Snaps a stored-pound load to the plate step for `displayUnit` (2.5 lb / 1.25 kg).
    static func roundedStoredPounds(
        _ storedPounds: Double,
        displayUnit: WeightDisplayUnit
    ) -> Double {
        let step = displayUnit == .pounds ? 2.5 : 1.25
        let display = displayValue(storedPounds: storedPounds, unit: displayUnit)
        let snapped = (display / step).rounded() * step
        return Self.storedPounds(displayValue: max(0, snapped), unit: displayUnit)
    }

    static func displayRange(unit: WeightDisplayUnit) -> ClosedRange<Double> {
        switch unit {
        case .pounds: return 0...1100
        case .kilograms: return 0...500
        }
    }

    /// Same magnitude as `displayRange` but allows negative values (net load: added minus assisted).
    static func signedNetDisplayRange(unit: WeightDisplayUnit) -> ClosedRange<Double> {
        let u = displayRange(unit: unit).upperBound
        return -u...u
    }

    static func clampNonNegativeDisplay(_ w: Double, unit: WeightDisplayUnit) -> Double {
        guard w.isFinite else { return 0 }
        let r = displayRange(unit: unit)
        return min(r.upperBound, max(r.lowerBound, w))
    }

    static func clampSignedNetDisplay(_ w: Double, unit: WeightDisplayUnit) -> Double {
        guard w.isFinite else { return 0 }
        let r = signedNetDisplayRange(unit: unit)
        return min(r.upperBound, max(r.lowerBound, w))
    }

    static func stepperStep(unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return 5
        case .kilograms: return 2.5
        }
    }

    static func formatDisplay(_ value: Double) -> String {
        if value == floor(value) { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }

    /// Plate-step labels that keep 1.25 kg / 2.5 lb precision (`63.75`, not `63.8`).
    static func formatPlateDisplay(_ value: Double) -> String {
        if value == floor(value) { return "\(Int(value))" }
        let hundredths = (value * 100).rounded() / 100
        if abs(hundredths * 10 - (hundredths * 10).rounded()) < 0.001 {
            return String(format: "%.1f", hundredths)
        }
        return String(format: "%.2f", hundredths)
    }

    /// Chart / numeric volume from stored lb·rep product.
    static func volumeDisplayValue(lbRep: Double, unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return lbRep
        case .kilograms: return lbRep / poundsPerKilogram
        }
    }

    /// Formats stored analytics volume (lb·rep) for the chosen display unit.
    static func formatVolumeLbRep(_ lbRep: Double, unit: WeightDisplayUnit) -> String {
        switch unit {
        case .pounds:
            let v = lbRep
            let s = v == floor(v) ? "\(Int(v))" : String(format: "%.0f", v)
            return "\(s) lb·rep"
        case .kilograms:
            let kgRep = lbRep / poundsPerKilogram
            let s = kgRep == floor(kgRep) ? "\(Int(kgRep))" : String(format: "%.0f", kgRep)
            return "\(s) kg·rep"
        }
    }
}

extension LoggedSet {
    /// Like `weightRepsDisplaySummary(unit:)` but converts from stored pounds when showing kg.
    func weightRepsDisplaySummary(displayUnit: WeightDisplayUnit) -> String {
        let unitLabel = displayUnit.shortLabel
        func wStr(_ storedLb: Double) -> String {
            let d = WeightStoreConversion.displayValue(storedPounds: storedLb, unit: displayUnit)
            return WeightStoreConversion.formatDisplay(d)
        }
        func seg(_ storedLb: Double, _ r: Int) -> String {
            let rw = r == 1 ? "rep" : "reps"
            return "\(wStr(storedLb)) \(unitLabel) × \(r) \(rw)"
        }
        if setType == .timed {
            let sec = max(0, reps)
            let m = sec / 60
            let s = sec % 60
            let timeStr = m > 0 ? String(format: "%d:%02d hold", m, s) : "\(s)s hold"
            let load = wStr(weight)
            return load == "0" ? timeStr : "\(load) \(unitLabel) · \(timeStr)"
        }
        if let unilateral {
            var parts = [
                "L \(seg(unilateral.leftWeight, unilateral.leftReps))",
                "R \(seg(unilateral.rightWeight, unilateral.rightReps))",
            ]
            for d in dropSegments {
                parts.append("→ " + seg(d.weight, d.reps))
            }
            return parts.joined(separator: " · ")
        }
        var parts = [seg(weight, reps)]
        for d in dropSegments {
            parts.append("→ " + seg(d.weight, d.reps))
        }
        return parts.joined(separator: " ")
    }
}

/// Whether effort is expressed as RPE (subjective intensity, 1–10 scale, where 10 = max effort)
/// or RIR (reps in reserve, 0 = failure, 4+ = plenty left).
enum EffortInputStyle: String, CaseIterable, Identifiable, Codable {
    case rpe
    case rir

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rpe: return "RPE"
        case .rir: return "RIR"
        }
    }

    var pickerLabel: String {
        switch self {
        case .rpe: return "RPE (Rate of Perceived Exertion)"
        case .rir: return "RIR (Reps in Reserve)"
        }
    }

    /// Convert a stored RPE value to its RIR equivalent (10 − RPE).
    func displayValue(fromRPE rpe: Double) -> Double {
        switch self {
        case .rpe: return rpe
        case .rir: return max(0, 10 - rpe)
        }
    }

    /// Convert a user-entered value back to RPE for storage.
    func toRPE(_ input: Double) -> Double {
        switch self {
        case .rpe: return input
        case .rir: return max(0, 10 - input)
        }
    }
}

@MainActor
final class UserPreferences: ObservableObject {
    private enum Keys {
        static let weightUnit = "fitlog.weightDisplayUnit"
        static let onboarding = "fitlog.hasCompletedOnboarding"
        static let gettingStartedDismissed = "fitlog.gettingStarted.dismissed"
        static let gettingStartedStarted = "fitlog.gettingStarted.startedWorkout"
        static let gettingStartedOpenedReadiness = "fitlog.gettingStarted.openedReadiness"
        static let gettingStartedLoggedSet = "fitlog.gettingStarted.loggedSet"
        static let gettingStartedFinished = "fitlog.gettingStarted.finishedWorkout"
        static let gettingStartedTriedPlan = "fitlog.gettingStarted.triedPlan"
        static let gettingStartedTriedRampIn = "fitlog.gettingStarted.triedRampIn"
        static let gettingStartedRestStep = "fitlog.gettingStarted.restStepCompleted"
        static let dismissedFirstRunTips = "fitlog.firstRun.dismissedTips"
        static let dismissedProgramAssignmentBanner = "fitlog.dismissedProgramAssignmentBanner"
        static let dismissedCardioGetStartedBanner = "fitlog.dismissedCardioGetStartedBanner"
        static let effortInputStyle = "fitlog.effortInputStyle"
        static let formGuideGender = "fitlog.formGuideGender"
        static let formGuideAngle = "fitlog.formGuideAngle"
        static let formGuideMuscleWikiOverrides = "fitlog.formGuideMuscleWikiOverrides"
        static let hasSeenPostWorkoutPaywall = "fitlog.hasSeenPostWorkoutPaywall"
        static let hasTriggeredReadinessInsight = "fitlog.hasTriggeredReadinessInsight"
        static let hasLoggedFirstWorkout = "fitlog.hasLoggedFirstWorkout"
        static let healthKitAuthorizationAttempted = "fitlog.healthKitAuthorizationAttempted"
        static let dismissedHomePremiumCard = "fitlog.dismissedHomePremiumCard"
        static let homePremiumCardSnoozeUntil = "fitlog.homePremiumCardSnoozeUntil"
        static let dismissedCoachUpgradeCard = "fitlog.dismissedCoachUpgradeCard"
        static let coachUpgradeCardSnoozedUntil = "fitlog.coachUpgradeCardSnoozedUntil"
        static let appLaunchCount = "fitlog.appLaunchCount"
        static let lastAppStoreReviewPromptAt = "fitlog.lastAppStoreReviewPromptAt"
        static let hasLoggedPersonalRecord = "fitlog.hasLoggedPersonalRecord"
        static let hasUnresolvedPurchaseFailure = "fitlog.hasUnresolvedPurchaseFailure"
        static let appStoreReviewPromptHistory = "fitlog.appStoreReviewPromptHistory"
        static let lastUserVisibleErrorAt = ReviewPromptSuppressionRecorder.lastUserVisibleErrorAtKey
        static let lastPaywallDismissedWithoutPurchaseAt = ReviewPromptSuppressionRecorder.lastPaywallDismissedWithoutPurchaseAtKey
        static let lastLaunchStartedAt = ReviewPromptSuppressionRecorder.lastLaunchStartedAtKey
        static let lastLaunchCleanExitAt = ReviewPromptSuppressionRecorder.lastLaunchCleanExitAtKey
        static let lastCrashDetectedAt = ReviewPromptSuppressionRecorder.lastCrashDetectedAtKey
    }

    private let defaults: UserDefaults

    @Published var weightDisplayUnit: WeightDisplayUnit {
        didSet { defaults.set(weightDisplayUnit.rawValue, forKey: Keys.weightUnit) }
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.onboarding) }
    }

    @Published var gettingStartedChecklistDismissed: Bool {
        didSet { defaults.set(gettingStartedChecklistDismissed, forKey: Keys.gettingStartedDismissed) }
    }

    @Published var gettingStartedStartedWorkout: Bool {
        didSet { defaults.set(gettingStartedStartedWorkout, forKey: Keys.gettingStartedStarted) }
    }

    @Published var gettingStartedOpenedReadiness: Bool {
        didSet { defaults.set(gettingStartedOpenedReadiness, forKey: Keys.gettingStartedOpenedReadiness) }
    }

    @Published var gettingStartedLoggedSet: Bool {
        didSet { defaults.set(gettingStartedLoggedSet, forKey: Keys.gettingStartedLoggedSet) }
    }

    @Published var gettingStartedFinishedWorkout: Bool {
        didSet { defaults.set(gettingStartedFinishedWorkout, forKey: Keys.gettingStartedFinished) }
    }

    @Published var gettingStartedTriedPlan: Bool {
        didSet { defaults.set(gettingStartedTriedPlan, forKey: Keys.gettingStartedTriedPlan) }
    }

    @Published var gettingStartedTriedRampIn: Bool {
        didSet { defaults.set(gettingStartedTriedRampIn, forKey: Keys.gettingStartedTriedRampIn) }
    }

    @Published var gettingStartedRestStepCompleted: Bool {
        didSet { defaults.set(gettingStartedRestStepCompleted, forKey: Keys.gettingStartedRestStep) }
    }

    @Published var dismissedFirstRunTipIDs: Set<String> {
        didSet { defaults.set(Array(dismissedFirstRunTipIDs).sorted(), forKey: Keys.dismissedFirstRunTips) }
    }

    var gettingStartedChecklistState: GettingStartedChecklistState {
        GettingStartedChecklistState(
            dismissed: gettingStartedChecklistDismissed,
            startedWorkout: gettingStartedStartedWorkout,
            openedReadiness: gettingStartedOpenedReadiness,
            loggedSet: gettingStartedLoggedSet,
            finishedWorkout: gettingStartedFinishedWorkout,
            triedPlan: gettingStartedTriedPlan,
            triedRampIn: gettingStartedTriedRampIn
        )
    }

    /// User hid the Home banner prompting them to assign workouts to the weekly program lineup.
    @Published var dismissedProgramAssignmentBanner: Bool {
        didSet { defaults.set(dismissedProgramAssignmentBanner, forKey: Keys.dismissedProgramAssignmentBanner) }
    }

    /// User dismissed the Home cardio get-started card.
    @Published var dismissedCardioGetStartedBanner: Bool {
        didSet { defaults.set(dismissedCardioGetStartedBanner, forKey: Keys.dismissedCardioGetStartedBanner) }
    }

    /// Whether the inline log row shows effort as RPE or RIR.
    @Published var effortInputStyle: EffortInputStyle {
        didSet { defaults.set(effortInputStyle.rawValue, forKey: Keys.effortInputStyle) }
    }

    @Published var formGuideGender: FormGuideGender {
        didSet { defaults.set(formGuideGender.rawValue, forKey: Keys.formGuideGender) }
    }

    @Published var formGuideAngle: FormGuideAngle {
        didSet { defaults.set(formGuideAngle.rawValue, forKey: Keys.formGuideAngle) }
    }

    /// User-selected MuscleWiki exercise id per FitLog exercise (wrong-video corrections).
    private var formGuideMuscleWikiOverridesStorage: [String: Int] {
        didSet { defaults.set(formGuideMuscleWikiOverridesStorage, forKey: Keys.formGuideMuscleWikiOverrides) }
    }

    @Published var hasSeenPostWorkoutPaywall: Bool {
        didSet { defaults.set(hasSeenPostWorkoutPaywall, forKey: Keys.hasSeenPostWorkoutPaywall) }
    }

    @Published var hasTriggeredReadinessInsight: Bool {
        didSet { defaults.set(hasTriggeredReadinessInsight, forKey: Keys.hasTriggeredReadinessInsight) }
    }

    @Published var hasLoggedFirstWorkout: Bool {
        didSet { defaults.set(hasLoggedFirstWorkout, forKey: Keys.hasLoggedFirstWorkout) }
    }

    @Published var healthKitAuthorizationAttempted: Bool {
        didSet { defaults.set(healthKitAuthorizationAttempted, forKey: Keys.healthKitAuthorizationAttempted) }
    }

    /// User permanently dismissed the Home Premium teaser card.
    @Published var dismissedHomePremiumCard: Bool {
        didSet { defaults.set(dismissedHomePremiumCard, forKey: Keys.dismissedHomePremiumCard) }
    }

    /// When set in the future, Home Premium card stays hidden until this date.
    @Published var homePremiumCardSnoozeUntil: Date? {
        didSet {
            if let homePremiumCardSnoozeUntil {
                defaults.set(homePremiumCardSnoozeUntil.timeIntervalSince1970, forKey: Keys.homePremiumCardSnoozeUntil)
            } else {
                defaults.removeObject(forKey: Keys.homePremiumCardSnoozeUntil)
            }
        }
    }

    /// User permanently dismissed the free Coach Premium upgrade card. The local tip stays.
    @Published var dismissedCoachUpgradeCard: Bool {
        didSet { defaults.set(dismissedCoachUpgradeCard, forKey: Keys.dismissedCoachUpgradeCard) }
    }

    /// When set in the future, the Coach Premium upgrade card stays hidden until this date.
    @Published var coachUpgradeCardSnoozedUntil: Date? {
        didSet {
            if let coachUpgradeCardSnoozedUntil {
                defaults.set(coachUpgradeCardSnoozedUntil.timeIntervalSince1970, forKey: Keys.coachUpgradeCardSnoozedUntil)
            } else {
                defaults.removeObject(forKey: Keys.coachUpgradeCardSnoozedUntil)
            }
        }
    }

    /// Process launches recorded for this install. `1` is the first launch.
    @Published private(set) var appLaunchCount: Int {
        didSet { defaults.set(appLaunchCount, forKey: Keys.appLaunchCount) }
    }

    /// Last time the in-app App Store review prompt was requested. Drives the 120-day cooldown.
    @Published private(set) var lastAppStoreReviewPromptAt: Date? {
        didSet {
            if let lastAppStoreReviewPromptAt {
                defaults.set(lastAppStoreReviewPromptAt.timeIntervalSince1970, forKey: Keys.lastAppStoreReviewPromptAt)
            } else {
                defaults.removeObject(forKey: Keys.lastAppStoreReviewPromptAt)
            }
        }
    }

    /// True after any completion sheet has included a personal record.
    @Published private(set) var hasLoggedPersonalRecord: Bool {
        didSet { defaults.set(hasLoggedPersonalRecord, forKey: Keys.hasLoggedPersonalRecord) }
    }

    /// Set when a purchase fails and cleared after a later successful purchase or restore.
    @Published private(set) var hasUnresolvedPurchaseFailure: Bool {
        didSet { defaults.set(hasUnresolvedPurchaseFailure, forKey: Keys.hasUnresolvedPurchaseFailure) }
    }

    /// Last user-visible error. Review prompts stay off for 24 hours after this.
    @Published private(set) var lastUserVisibleErrorAt: Date? {
        didSet { persistOptionalDate(lastUserVisibleErrorAt, forKey: Keys.lastUserVisibleErrorAt) }
    }

    /// Last paywall dismiss without a purchase or trial. Review prompts stay off for 24 hours after this.
    @Published private(set) var lastPaywallDismissedWithoutPurchaseAt: Date? {
        didSet {
            persistOptionalDate(
                lastPaywallDismissedWithoutPurchaseAt,
                forKey: Keys.lastPaywallDismissedWithoutPurchaseAt
            )
        }
    }

    /// Detected when the previous process started and never recorded a clean exit.
    @Published private(set) var lastCrashDetectedAt: Date? {
        didSet { persistOptionalDate(lastCrashDetectedAt, forKey: Keys.lastCrashDetectedAt) }
    }

    /// True after this process has recorded its launch. Resume must wait for that.
    private var didRecordLaunchThisProcess = false

    /// The current process is the install's first launch (or launch has not been recorded yet).
    var isFirstLaunch: Bool { appLaunchCount <= 1 }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: Keys.weightUnit),
           let u = WeightDisplayUnit(rawValue: raw) {
            _weightDisplayUnit = Published(initialValue: u)
        } else {
            _weightDisplayUnit = Published(initialValue: .pounds)
        }
        _hasCompletedOnboarding = Published(initialValue: defaults.bool(forKey: Keys.onboarding))
        _gettingStartedChecklistDismissed = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedDismissed))
        _gettingStartedStartedWorkout = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedStarted))
        _gettingStartedOpenedReadiness = Published(initialValue: Self.resolvedOpenedReadiness(from: defaults))
        _gettingStartedLoggedSet = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedLoggedSet))
        _gettingStartedFinishedWorkout = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedFinished))
        _gettingStartedTriedPlan = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedTriedPlan))
        _gettingStartedTriedRampIn = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedTriedRampIn))
        _gettingStartedRestStepCompleted = Published(initialValue: defaults.bool(forKey: Keys.gettingStartedRestStep))
        let storedTips = defaults.stringArray(forKey: Keys.dismissedFirstRunTips) ?? []
        _dismissedFirstRunTipIDs = Published(initialValue: Set(storedTips))
        _dismissedProgramAssignmentBanner = Published(initialValue: defaults.bool(forKey: Keys.dismissedProgramAssignmentBanner))
        _dismissedCardioGetStartedBanner = Published(initialValue: defaults.bool(forKey: Keys.dismissedCardioGetStartedBanner))
        if let raw = defaults.string(forKey: Keys.effortInputStyle),
           let style = EffortInputStyle(rawValue: raw) {
            _effortInputStyle = Published(initialValue: style)
        } else {
            _effortInputStyle = Published(initialValue: .rpe)
        }
        if let raw = defaults.string(forKey: Keys.formGuideGender),
           let gender = FormGuideGender(rawValue: raw) {
            _formGuideGender = Published(initialValue: gender)
        } else {
            _formGuideGender = Published(initialValue: .male)
        }
        if let raw = defaults.string(forKey: Keys.formGuideAngle),
           let angle = FormGuideAngle(rawValue: raw) {
            _formGuideAngle = Published(initialValue: angle)
        } else {
            _formGuideAngle = Published(initialValue: .front)
        }
        let overrideDict = defaults.dictionary(forKey: Keys.formGuideMuscleWikiOverrides) as? [String: Int] ?? [:]
        formGuideMuscleWikiOverridesStorage = overrideDict
        _hasSeenPostWorkoutPaywall = Published(initialValue: defaults.bool(forKey: Keys.hasSeenPostWorkoutPaywall))
        _hasTriggeredReadinessInsight = Published(initialValue: defaults.bool(forKey: Keys.hasTriggeredReadinessInsight))
        _hasLoggedFirstWorkout = Published(initialValue: defaults.bool(forKey: Keys.hasLoggedFirstWorkout))
        _healthKitAuthorizationAttempted = Published(initialValue: defaults.bool(forKey: Keys.healthKitAuthorizationAttempted))
        _dismissedHomePremiumCard = Published(initialValue: defaults.bool(forKey: Keys.dismissedHomePremiumCard))
        if defaults.object(forKey: Keys.homePremiumCardSnoozeUntil) != nil {
            let interval = defaults.double(forKey: Keys.homePremiumCardSnoozeUntil)
            _homePremiumCardSnoozeUntil = Published(initialValue: Date(timeIntervalSince1970: interval))
        } else {
            _homePremiumCardSnoozeUntil = Published(initialValue: nil)
        }
        _dismissedCoachUpgradeCard = Published(initialValue: defaults.bool(forKey: Keys.dismissedCoachUpgradeCard))
        if defaults.object(forKey: Keys.coachUpgradeCardSnoozedUntil) != nil {
            let interval = defaults.double(forKey: Keys.coachUpgradeCardSnoozedUntil)
            _coachUpgradeCardSnoozedUntil = Published(initialValue: Date(timeIntervalSince1970: interval))
        } else {
            _coachUpgradeCardSnoozedUntil = Published(initialValue: nil)
        }
        _appLaunchCount = Published(initialValue: defaults.integer(forKey: Keys.appLaunchCount))
        if defaults.object(forKey: Keys.lastAppStoreReviewPromptAt) != nil {
            let interval = defaults.double(forKey: Keys.lastAppStoreReviewPromptAt)
            _lastAppStoreReviewPromptAt = Published(initialValue: Date(timeIntervalSince1970: interval))
        } else {
            _lastAppStoreReviewPromptAt = Published(initialValue: nil)
        }
        _hasLoggedPersonalRecord = Published(initialValue: defaults.bool(forKey: Keys.hasLoggedPersonalRecord))
        _hasUnresolvedPurchaseFailure = Published(initialValue: defaults.bool(forKey: Keys.hasUnresolvedPurchaseFailure))
        _lastUserVisibleErrorAt = Published(initialValue: Self.storedDate(forKey: Keys.lastUserVisibleErrorAt, defaults: defaults))
        _lastPaywallDismissedWithoutPurchaseAt = Published(
            initialValue: Self.storedDate(forKey: Keys.lastPaywallDismissedWithoutPurchaseAt, defaults: defaults)
        )
        _lastCrashDetectedAt = Published(initialValue: Self.storedDate(forKey: Keys.lastCrashDetectedAt, defaults: defaults))
    }

    func formGuideMuscleWikiOverride(for exerciseId: UUID) -> Int? {
        formGuideMuscleWikiOverridesStorage[exerciseId.uuidString]
    }

    func setFormGuideMuscleWikiOverride(_ muscleWikiId: Int?, for exerciseId: UUID) {
        var copy = formGuideMuscleWikiOverridesStorage
        if let muscleWikiId {
            copy[exerciseId.uuidString] = muscleWikiId
        } else {
            copy.removeValue(forKey: exerciseId.uuidString)
        }
        formGuideMuscleWikiOverridesStorage = copy
    }

    func markOnboardingComplete() {
        hasCompletedOnboarding = true
    }

    func dismissFirstRunTip(_ tip: FirstRunTipID) {
        dismissedFirstRunTipIDs.insert(tip.rawValue)
    }

    /// Missing key: people who already finished a workout before this row shipped
    /// should not see Getting started return. New users start unchecked.
    static func resolvedOpenedReadiness(from defaults: UserDefaults) -> Bool {
        if defaults.object(forKey: Keys.gettingStartedOpenedReadiness) != nil {
            return defaults.bool(forKey: Keys.gettingStartedOpenedReadiness)
        }
        return defaults.bool(forKey: Keys.gettingStartedFinished)
    }

    /// Replay tips and erase-all restore the Getting started checklist.
    func resetFirstRunGuidance() {
        gettingStartedChecklistDismissed = false
        gettingStartedStartedWorkout = false
        gettingStartedOpenedReadiness = false
        gettingStartedLoggedSet = false
        gettingStartedFinishedWorkout = false
        gettingStartedTriedPlan = false
        gettingStartedTriedRampIn = false
        gettingStartedRestStepCompleted = false
        dismissedFirstRunTipIDs = []
    }

    /// After erase-all / account deletion so the next session can see onboarding again.
    func resetFirstRunExperience() {
        hasCompletedOnboarding = false
        resetFirstRunGuidance()
        dismissedProgramAssignmentBanner = false
        dismissedCardioGetStartedBanner = false
        dismissedHomePremiumCard = false
        homePremiumCardSnoozeUntil = nil
        dismissedCoachUpgradeCard = false
        coachUpgradeCardSnoozedUntil = nil
        hasLoggedFirstWorkout = false
        hasSeenPostWorkoutPaywall = false
        lastAppStoreReviewPromptAt = nil
        hasLoggedPersonalRecord = false
        hasUnresolvedPurchaseFailure = false
        clearReviewPromptSuppressionState()
    }

    /// UI-test review probe: eligible completion, no leftover cooldown from an earlier launch.
    func prepareForUITestReviewProbe() {
        lastAppStoreReviewPromptAt = nil
        hasLoggedPersonalRecord = false
        hasUnresolvedPurchaseFailure = false
        clearReviewPromptSuppressionState()
        if appLaunchCount < 2 {
            let needed = 2 - appLaunchCount
            for _ in 0..<needed {
                recordAppLaunch()
            }
        }
    }

    /// UI tests: avoid blocking flows with onboarding or coach UI.
    func applyUITestDefaults() {
        hasCompletedOnboarding = true
        gettingStartedChecklistDismissed = true
        dismissedFirstRunTipIDs = Set(FirstRunTipID.allCases.map(\.rawValue))
        dismissedProgramAssignmentBanner = true
        dismissedCardioGetStartedBanner = true
        dismissedHomePremiumCard = true
        homePremiumCardSnoozeUntil = nil
        dismissedCoachUpgradeCard = false
        coachUpgradeCardSnoozedUntil = nil
        effortInputStyle = .rpe
    }

    func snoozeCoachUpgradeCard(from now: Date = .now) {
        coachUpgradeCardSnoozedUntil = PremiumPromptPolicy.homeCardSnoozeDeadline(from: now)
    }

    func recordAppLaunch() {
        appLaunchCount += 1
    }

    /// Returns true only the first time a completion sheet includes a personal record.
    func registerFirstPersonalRecordIfNeeded(personalRecordCount: Int) -> Bool {
        guard personalRecordCount > 0 else { return false }
        guard !hasLoggedPersonalRecord else { return false }
        hasLoggedPersonalRecord = true
        return true
    }

    func recordAppStoreReviewPrompt(at date: Date) {
        var history = appStoreReviewPromptHistory(now: date)
        history.append(date)
        persistPromptHistory(history.map(\.timeIntervalSince1970), now: date)
        lastAppStoreReviewPromptAt = date
    }

    /// Rolling prompt epochs, seeding from `lastAppStoreReviewPromptAt` when history is empty.
    func appStoreReviewPromptHistory(now: Date = Date()) -> [Date] {
        var epochs = storedPromptHistoryEpochs()
        if epochs.isEmpty, let lastAppStoreReviewPromptAt {
            epochs = [lastAppStoreReviewPromptAt.timeIntervalSince1970]
            persistPromptHistory(epochs, now: now)
        }
        let dates = epochs.map { Date(timeIntervalSince1970: $0) }
        let pruned = AppStoreReviewPromptPolicy.prunedPromptHistory(dates, now: now)
        persistPromptHistory(pruned.map(\.timeIntervalSince1970), now: now)
        return pruned
    }

    func recordPurchaseFailure(at date: Date = Date()) {
        hasUnresolvedPurchaseFailure = true
        recordUserVisibleError(at: date)
    }

    func clearPurchaseFailure() {
        guard hasUnresolvedPurchaseFailure else { return }
        hasUnresolvedPurchaseFailure = false
    }

    func recordUserVisibleError(at date: Date = Date()) {
        lastUserVisibleErrorAt = date
    }

    func recordPaywallDismissedWithoutPurchase(at date: Date = Date()) {
        lastPaywallDismissedWithoutPurchaseAt = date
    }

    /// Reloads suppression timestamps written by `ReviewPromptSuppressionRecorder`.
    func reloadReviewPromptSuppressionState() {
        lastUserVisibleErrorAt = Self.storedDate(forKey: Keys.lastUserVisibleErrorAt, defaults: defaults)
        lastPaywallDismissedWithoutPurchaseAt = Self.storedDate(
            forKey: Keys.lastPaywallDismissedWithoutPurchaseAt,
            defaults: defaults
        )
        lastCrashDetectedAt = Self.storedDate(forKey: Keys.lastCrashDetectedAt, defaults: defaults)
    }

    /// Detects a crash from the previous process, then marks this launch as started.
    func recordLaunchStarted(at date: Date = Date()) {
        let previousStart = Self.storedDate(forKey: Keys.lastLaunchStartedAt, defaults: defaults)
        let previousCleanExit = Self.storedDate(forKey: Keys.lastLaunchCleanExitAt, defaults: defaults)
        if let previousStart, previousCleanExit == nil || previousCleanExit! < previousStart {
            lastCrashDetectedAt = date
        }
        defaults.set(date.timeIntervalSince1970, forKey: Keys.lastLaunchStartedAt)
        defaults.removeObject(forKey: Keys.lastLaunchCleanExitAt)
        didRecordLaunchThisProcess = true
    }

    func recordCleanLaunchExit(at date: Date = Date()) {
        defaults.set(date.timeIntervalSince1970, forKey: Keys.lastLaunchCleanExitAt)
    }

    /// After a clean background, returning to the foreground starts a new session so a later crash is visible.
    /// Cold-start `scenePhase == .active` can run before launch is recorded; ignore that case.
    func recordForegroundResume(at date: Date = Date()) {
        guard didRecordLaunchThisProcess else { return }
        let previousStart = Self.storedDate(forKey: Keys.lastLaunchStartedAt, defaults: defaults)
        let previousCleanExit = Self.storedDate(forKey: Keys.lastLaunchCleanExitAt, defaults: defaults)
        guard let previousStart, let previousCleanExit, previousCleanExit >= previousStart else { return }
        recordLaunchStarted(at: date)
    }

    private func clearReviewPromptSuppressionState() {
        defaults.removeObject(forKey: Keys.appStoreReviewPromptHistory)
        lastUserVisibleErrorAt = nil
        lastPaywallDismissedWithoutPurchaseAt = nil
        lastCrashDetectedAt = nil
        defaults.removeObject(forKey: Keys.lastLaunchStartedAt)
        defaults.removeObject(forKey: Keys.lastLaunchCleanExitAt)
    }

    private func persistOptionalDate(_ date: Date?, forKey key: String) {
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func storedDate(forKey key: String, defaults: UserDefaults) -> Date? {
        ReviewPromptSuppressionRecorder.date(forKey: key, defaults: defaults)
    }

    private func storedPromptHistoryEpochs() -> [Double] {
        if let values = defaults.array(forKey: Keys.appStoreReviewPromptHistory) as? [Double] {
            return values
        }
        if let values = defaults.array(forKey: Keys.appStoreReviewPromptHistory) as? [NSNumber] {
            return values.map(\.doubleValue)
        }
        return []
    }

    private func persistPromptHistory(_ epochs: [Double], now: Date) {
        let dates = epochs.map { Date(timeIntervalSince1970: $0) }
        let pruned = AppStoreReviewPromptPolicy.prunedPromptHistory(dates, now: now)
        if pruned.isEmpty {
            defaults.removeObject(forKey: Keys.appStoreReviewPromptHistory)
        } else {
            defaults.set(pruned.map(\.timeIntervalSince1970), forKey: Keys.appStoreReviewPromptHistory)
        }
    }
}
