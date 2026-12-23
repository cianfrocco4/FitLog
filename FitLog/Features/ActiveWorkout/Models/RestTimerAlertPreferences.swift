//
//  RestTimerAlertPreferences.swift
//  FitLog
//
//  UserDefaults-backed rest-timer alert settings. Persistence stays in
//  UserDefaults so Schema V6 stays untouched.
//

import Foundation

struct RestTimerAlertSettings: Equatable, Sendable {
    var dontInterruptAudio: Bool
    var hapticsOnly: Bool

    static let `default` = RestTimerAlertSettings(
        dontInterruptAudio: true,
        hapticsOnly: false
    )
}

enum RestTimerAlertPreferences {
    static let dontInterruptAudioKey = RestTimerNotification.dontInterruptAudioDefaultsKey
    static let hapticsOnlyKey = RestTimerNotification.hapticsOnlyDefaultsKey

    static func load(defaults: UserDefaults = .standard) -> RestTimerAlertSettings {
        RestTimerAlertSettings(
            dontInterruptAudio: bool(
                defaults: defaults,
                key: dontInterruptAudioKey,
                default: RestTimerAlertSettings.default.dontInterruptAudio
            ),
            hapticsOnly: bool(
                defaults: defaults,
                key: hapticsOnlyKey,
                default: RestTimerAlertSettings.default.hapticsOnly
            )
        )
    }

    static func save(_ settings: RestTimerAlertSettings, defaults: UserDefaults = .standard) {
        defaults.set(settings.dontInterruptAudio, forKey: dontInterruptAudioKey)
        defaults.set(settings.hapticsOnly, forKey: hapticsOnlyKey)
    }

    static func setDontInterruptAudio(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: dontInterruptAudioKey)
    }

    static func setHapticsOnly(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: hapticsOnlyKey)
    }

    /// `UserDefaults.bool(forKey:)` returns `false` when the key is missing, so
    /// defaults must be applied from `object(forKey:)`.
    private static func bool(defaults: UserDefaults, key: String, default defaultValue: Bool) -> Bool {
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.bool(forKey: key)
    }
}
