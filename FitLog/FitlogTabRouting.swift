//
//  FitlogTabRouting.swift
//  FitLog
//
//  Lets deep-linked flows (e.g. split builder success) switch the root TabView.
//  No persisted schema — in-memory routing only.
//

import SwiftUI

enum FitlogRootTab: Int, Hashable {
    case home = 0
    case plan = 1
    case history = 2
    case coach = 3
    case more = 4

    /// `fitlog://uitest/tab/{name}` (UI-test harness only).
    var deepLinkName: String {
        switch self {
        case .home: return "home"
        case .plan: return "plan"
        case .history: return "history"
        case .coach: return "coach"
        case .more: return "more"
        }
    }

    init?(deepLinkName: String) {
        switch deepLinkName.lowercased() {
        case "home": self = .home
        case "plan": self = .plan
        case "history": self = .history
        case "coach": self = .coach
        case "more": self = .more
        default: return nil
        }
    }

    var firstRunTab: FirstRunTab {
        switch self {
        case .home: return .home
        case .plan: return .plan
        case .history: return .history
        case .coach: return .coach
        case .more: return .more
        }
    }
}

/// In-memory Coach tab routing (e.g. Plan tab opens the split builder with plan context).
extension Notification.Name {
    /// Home / onboarding asks Plan to present the program builder sheet.
    static let fitlogOpenProgramBuilder = Notification.Name("fitlogOpenProgramBuilder")
    /// Home / onboarding presents the dynamic program builder (`SplitBuilderView`) on Home.
    static let fitlogPresentSplitBuilder = Notification.Name("fitlogPresentSplitBuilder")
    /// Posted after erase-all-app-data so first-run flags and tips can reset.
    static let fitlogDidEraseUserData = Notification.Name("fitlogDidEraseUserData")
    /// Posted after More → Replay tips so the tab shell can refresh live tip eligibility.
    static let fitlogReplayFirstRunTips = Notification.Name("fitlogReplayFirstRunTips")
    /// Posted when a post-onboarding Home sheet dismisses so tips can appear.
    static let fitlogFirstRunSheetDismissed = Notification.Name("fitlogFirstRunSheetDismissed")
    /// Posted after a JSON / `.fitlog` backup restore writes Training Limitations.
    static let fitlogDidRestoreUserBackup = Notification.Name("fitlogDidRestoreUserBackup")
    /// Posted when the calendar “today” moves into a new dynamic program block (multi-block programs).
    static let fitlogDynamicProgramBlockChanged = Notification.Name("fitlogDynamicProgramBlockChanged")
    /// Posted after a workout session is saved to history (readiness/widget refresh).
    static let fitlogWorkoutCompleted = Notification.Name("fitlogWorkoutCompleted")
    /// Posted after today's readiness snapshot is saved, so Coach can refresh its local tip.
    static let fitlogReadinessDidUpdate = Notification.Name("fitlogReadinessDidUpdate")
    /// Opens Plan and presents a routine / program import preview. `object` is the import `URL`.
    static let fitlogOpenRoutineImport = Notification.Name("fitlogOpenRoutineImport")
    /// Opens History → Sessions and pushes session detail. `object` is the session `UUID`.
    static let fitlogOpenHistorySession = Notification.Name("fitlogOpenHistorySession")
    /// Opens Home → Readiness detail (e.g. readiness widget tap).
    static let fitlogOpenReadinessDetail = Notification.Name("fitlogOpenReadinessDetail")
    /// A StoreKit or RevenueCat purchase failed (not a user cancellation).
    static let fitlogPurchaseFailed = Notification.Name("fitlogPurchaseFailed")
    /// A purchase or restore left Premium active, clearing a prior purchase failure.
    static let fitlogPurchaseSucceeded = Notification.Name("fitlogPurchaseSucceeded")
    /// A user-visible error was presented (save, export, restore, Health sync, purchase).
    static let fitlogUserVisibleError = Notification.Name("fitlogUserVisibleError")
    /// A paywall closed without a purchase or trial start.
    static let fitlogPaywallDismissedWithoutPurchase = Notification.Name("fitlogPaywallDismissedWithoutPurchase")
}

enum FitLogDeepLink: Equatable {
    /// Opens Home and presents new-workout / current-workout pull-up.
    case quickLog
    /// Opens the app to Home without starting a log flow (e.g. empty readiness widget).
    case open
    /// Opens Home and navigates to Readiness detail.
    case readiness
    /// UI-test / living-user screenshot harness: switch the root tab. Ignored in production.
    case uitestTab(FitlogRootTab)
    /// Opens Plan and previews a shared routine or program. Payload is validated later.
    case importRoutine

    init?(url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "carbide" {
            guard url.host?.lowercased() == "import" else { return nil }
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard path.isEmpty else { return nil }
            self = .importRoutine
            return
        }
        guard scheme == "fitlog" else { return nil }
        switch url.host?.lowercased() {
        case "quick-log":
            self = .quickLog
        case "open", "home":
            self = .open
        case "readiness":
            self = .readiness
        case "import":
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard path.isEmpty else { return nil }
            self = .importRoutine
        case "uitest":
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count >= 2,
                  parts[0].lowercased() == "tab",
                  let tab = FitlogRootTab(deepLinkName: parts[1])
            else { return nil }
            self = .uitestTab(tab)
        default:
            return nil
        }
    }
}

enum FitlogCoachDeepLink: Equatable {
    case idle
    /// Opens the program builder wizard; prefill is merged into “Additional notes” on the generation request.
    case openDynamicProgramBuilder(prefill: String?)
    /// Switches to Coach and prefills the composer. The lifter can edit or send.
    case askCoach(prompt: String)
}

private struct FitlogRootTabSelectionKey: EnvironmentKey {
    static let defaultValue: Binding<FitlogRootTab>? = nil
}

private struct FitlogCoachDeepLinkKey: EnvironmentKey {
    static var defaultValue: Binding<FitlogCoachDeepLink> { .constant(.idle) }
}

private struct FitlogAISplitCoachPrefillKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private struct FitlogOpenInSessionCoachKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// When non-nil, child views can switch tabs via the binding (e.g. open Plan after applying a split).
    var fitlogRootTabSelection: Binding<FitlogRootTab>? {
        get { self[FitlogRootTabSelectionKey.self] }
        set { self[FitlogRootTabSelectionKey.self] = newValue }
    }

    /// Switch Coach tab and optionally present the program builder with prefilled plan context.
    var fitlogCoachDeepLink: Binding<FitlogCoachDeepLink> {
        get { self[FitlogCoachDeepLinkKey.self] }
        set { self[FitlogCoachDeepLinkKey.self] = newValue }
    }

    /// Merged into the program builder’s “Additional notes” once when non-nil (Plan / Coach deep link).
    var fitlogAISplitCoachPrefill: String? {
        get { self[FitlogAISplitCoachPrefillKey.self] }
        set { self[FitlogAISplitCoachPrefillKey.self] = newValue }
    }

    /// When set, Ask Coach from the logger History pane stays in the workout Coach half-sheet.
    var fitlogOpenInSessionCoach: (() -> Void)? {
        get { self[FitlogOpenInSessionCoachKey.self] }
        set { self[FitlogOpenInSessionCoachKey.self] = newValue }
    }
}
