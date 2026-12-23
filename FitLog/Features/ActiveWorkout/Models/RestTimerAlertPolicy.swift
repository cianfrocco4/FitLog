//
//  RestTimerAlertPolicy.swift
//  FitLog
//
//  Deterministic mapping from rest-timer alert preferences to foreground
//  playback and background notification sound.
//

import Foundation
import UserNotifications

enum RestTimerForegroundPlayback: Equatable, Sendable {
    /// No audio. Haptics still fire.
    case silent
    /// In-memory chime mixed with `.playback` + mix/duck so Spotify and Apple Music keep playing.
    case duckedChime
    /// Existing interrupting system alert (`AudioServicesPlaySystemSound(1005)`).
    case standardSystemAlert
}

struct RestTimerForegroundAlertPlan: Equatable, Sendable {
    var playback: RestTimerForegroundPlayback
    var playsHaptics: Bool
    var usesPlaybackCategory: Bool
    var mixesWithOthers: Bool
    var ducksOthers: Bool
    var notifiesOthersOnDeactivation: Bool
}

enum RestTimerBackgroundNotificationSound: Equatable, Sendable {
    case silent
    case systemDefault
}

enum RestTimerAlertPolicy {
    /// iOS local-notification sounds cannot mix or duck another app's audio.
    /// `UNNotificationSound.default` interrupts or lowers Spotify and Apple Music
    /// when the banner is delivered in the background. The least-intrusive honest
    /// policy is a silent notification whenever the user asked Carbide not to
    /// interrupt audio, or chose haptics only. Foreground rest-complete still
    /// plays the ducked chime unless haptics-only is on.
    static let backgroundSilentNotificationConstraint =
        "iOS notification sounds cannot duck other audio. Background rest alerts stay silent when Don't interrupt audio or Haptics only is on."

    static func foregroundPlan(for settings: RestTimerAlertSettings) -> RestTimerForegroundAlertPlan {
        if settings.hapticsOnly {
            return RestTimerForegroundAlertPlan(
                playback: .silent,
                playsHaptics: true,
                usesPlaybackCategory: false,
                mixesWithOthers: false,
                ducksOthers: false,
                notifiesOthersOnDeactivation: false
            )
        }
        if settings.dontInterruptAudio {
            return RestTimerForegroundAlertPlan(
                playback: .duckedChime,
                playsHaptics: true,
                usesPlaybackCategory: true,
                mixesWithOthers: true,
                ducksOthers: true,
                notifiesOthersOnDeactivation: true
            )
        }
        return RestTimerForegroundAlertPlan(
            playback: .standardSystemAlert,
            playsHaptics: true,
            usesPlaybackCategory: false,
            mixesWithOthers: false,
            ducksOthers: false,
            notifiesOthersOnDeactivation: false
        )
    }

    static func backgroundNotificationSound(
        for settings: RestTimerAlertSettings
    ) -> RestTimerBackgroundNotificationSound {
        if settings.hapticsOnly || settings.dontInterruptAudio {
            return .silent
        }
        return .systemDefault
    }

    static func unNotificationSound(
        defaults: UserDefaults = .standard
    ) -> UNNotificationSound? {
        RestTimerNotification.restCompleteSound(defaults: defaults)
    }

    static func unNotificationSound(
        for settings: RestTimerAlertSettings
    ) -> UNNotificationSound? {
        switch backgroundNotificationSound(for: settings) {
        case .silent:
            return nil
        case .systemDefault:
            return .default
        }
    }
}
