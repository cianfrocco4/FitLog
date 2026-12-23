//
//  RestTimerAlertSettingsPresentation.swift
//  FitLog
//
//  Copy for More → Training → Rest timer alerts.
//

import Foundation

enum RestTimerAlertSettingsPresentation {
    static let moreRowTitle = "Rest timer alerts"
    static let moreRowHint = "Opens rest-timer sound and haptic options"
    static let screenTitle = "Rest Timer Alerts"
    static let dontInterruptAudioTitle = "Don't interrupt audio"
    static let hapticsOnlyTitle = "Haptics only"
    static let dontInterruptAudioHint =
        "Ducks Spotify and Apple Music for a short chime instead of stopping playback"
    static let hapticsOnlyHint =
        "Mutes rest-complete sound. In-app rest complete uses haptics."
    static let hapticsOnlySoundMutedCaption =
        "Alert sound is muted. In the app, rest complete uses haptics only. In the background, the rest notification arrives as a silent banner without sound or vibration."
    static let musicFriendlyForegroundCaption =
        "In the app, rest complete ducks your music and plays a short chime, then restores full volume."
    static let musicFriendlyBackgroundCaption =
        "When Carbide is in the background, the rest notification arrives as a silent banner without sound or vibration so Spotify and Apple Music keep playing. iOS notification sounds cannot duck other audio."
    static let standardAlertCaption =
        "Rest complete uses the standard alert sound, which can pause or lower other audio."
    static let hapticsAlwaysCaption =
        "In-app rest-timer haptics fire in every mode. Background notifications include sound and vibration only when Don't interrupt audio and Haptics only are both off."

    static func footerCaption(for settings: RestTimerAlertSettings) -> String {
        if settings.hapticsOnly {
            return hapticsOnlySoundMutedCaption + " " + hapticsAlwaysCaption
        }
        if settings.dontInterruptAudio {
            return musicFriendlyForegroundCaption + " " + musicFriendlyBackgroundCaption + " " + hapticsAlwaysCaption
        }
        return standardAlertCaption + " " + hapticsAlwaysCaption
    }

    static func isDontInterruptAudioEnabled(hapticsOnly: Bool) -> Bool {
        !hapticsOnly
    }
}
