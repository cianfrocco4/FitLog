//
//  OnboardingCopy.swift
//  FitLog
//
//  Value-first first-run copy. Keep welcome and tour language concise.
//

import Foundation

enum OnboardingCopy {
    static let welcomeHeadline = "Know what to train today"
    static let getStarted = "Get started"

    static let benefitPlanTitle = "A week that fits you"
    static let benefitPlanDetail = "Set your training days once. Home shows today’s session."

    static let benefitLogTitle = "Log sets as you lift"
    static let benefitLogDetail = "Start a session, record the work, and keep moving."

    static let benefitAdjustTitle = "Change the plan anytime"
    static let benefitAdjustDetail = "Move days, rest, and weekly volume from Plan."

    static let startChoiceTitle = "How do you want to start?"
    static let startChoiceDetail = "You can do the other later from Home."

    static let planWeekTitle = "Plan my week"
    static let planWeekDetail = "Schedule training days so Home knows what to start."

    static let logWorkoutTitle = "Log a workout"
    static let logWorkoutDetail = "Create a session and start logging now."

    static let switchingAppsTitle = "Switching from Hevy, Strong, Fitbod…?"
    static let switchingAppsDetail = "Import workout history from another app. No account needed."
    static let switchingAppsHint = "Opens a CSV file picker and import preview. History is saved only after you confirm."

    static let exploreTitle = "I'll explore first"

    static let weeklyRhythmTitle = "Weekly rhythm"
    static let weeklyRhythmDetail = "How many sessions should this week aim for? You can change this in Plan."
    static let weeklyRhythmContinueHint = "Continues to optional training notes, then today’s ready workout"

    static let achesTitle = "Any nagging aches?"
    static let achesDetail = "Optional. Carbide can keep matching movements conservative. Skip if nothing applies."
    static let achesSkip = "Skip"
    static let achesContinue = "Continue"
    static let achesDisclaimer = LimitationCopy.preferencesFooter
    static let achesClinicianNotice = LimitationCopy.clinicianNotice
    static let achesRegionHint = "Selects a body area to keep training conservative"
    static let achesSideHint = "Selects Left, Right, or Both for the selected area"
    static let achesSkipHint = "Continues without saving training notes"
    static let achesContinueHint = "Saves selected areas and shows today’s ready workout"

    static let day1Title = "Today’s workout is ready"
    static let day1Detail = "Start now, or keep it on Home for later."
    static let day1StartNow = "Start Now"
    static let day1Later = "Later"
    static let day1StartNowHint = "Starts this workout immediately"
    static let day1LaterHint = "Opens Home with this workout ready in Today"

    static let exploreTourBody = "Start a workout now, or set a weekly plan when you want Home to line up today’s session."
}
