//
//  ReviewPromptSuppressionRecorder.swift
//  FitLog
//
//  Writes review-prompt suppression timestamps to UserDefaults.
//  Call sites that do not hold UserPreferences use this recorder; UserPreferences
//  reads the same keys when building eligibility context.
//

import Foundation

enum ReviewPromptSuppressionRecorder {
    static let lastUserVisibleErrorAtKey = "fitlog.lastUserVisibleErrorAt"
    static let lastPaywallDismissedWithoutPurchaseAtKey = "fitlog.lastPaywallDismissedWithoutPurchaseAt"
    static let lastLaunchStartedAtKey = "fitlog.lastLaunchStartedAt"
    static let lastLaunchCleanExitAtKey = "fitlog.lastLaunchCleanExitAt"
    static let lastCrashDetectedAtKey = "fitlog.lastCrashDetectedAt"

    static func recordUserVisibleError(
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) {
        defaults.set(date.timeIntervalSince1970, forKey: lastUserVisibleErrorAtKey)
        if defaults === UserDefaults.standard {
            NotificationCenter.default.post(name: .fitlogUserVisibleError, object: nil)
        }
    }

    /// File-picker cancel is not a user-visible failure and must not suppress review prompts.
    static func isUserCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
            return true
        }
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isUserCancellation(underlying)
        }
        return false
    }

    static func recordUserVisibleErrorIfNeeded(
        _ error: Error,
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) {
        guard !isUserCancellation(error) else { return }
        recordUserVisibleError(at: date, defaults: defaults)
    }

    static func recordPaywallDismissedWithoutPurchase(
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) {
        defaults.set(date.timeIntervalSince1970, forKey: lastPaywallDismissedWithoutPurchaseAtKey)
    }

    static func recordCleanLaunchExit(
        at date: Date = Date(),
        defaults: UserDefaults = .standard
    ) {
        defaults.set(date.timeIntervalSince1970, forKey: lastLaunchCleanExitAtKey)
    }

    static func date(forKey key: String, defaults: UserDefaults) -> Date? {
        guard defaults.object(forKey: key) != nil else { return nil }
        return Date(timeIntervalSince1970: defaults.double(forKey: key))
    }
}
