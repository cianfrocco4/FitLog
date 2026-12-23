//
//  RestTimerAlertSettingsModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable
@MainActor
final class RestTimerAlertSettingsModel {
    var dontInterruptAudio: Bool
    var hapticsOnly: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let settings = RestTimerAlertPreferences.load(defaults: defaults)
        dontInterruptAudio = settings.dontInterruptAudio
        hapticsOnly = settings.hapticsOnly
    }

    var settings: RestTimerAlertSettings {
        RestTimerAlertSettings(
            dontInterruptAudio: dontInterruptAudio,
            hapticsOnly: hapticsOnly
        )
    }

    func setDontInterruptAudio(_ value: Bool) {
        dontInterruptAudio = value
        RestTimerAlertPreferences.setDontInterruptAudio(value, defaults: defaults)
    }

    func setHapticsOnly(_ value: Bool) {
        hapticsOnly = value
        RestTimerAlertPreferences.setHapticsOnly(value, defaults: defaults)
    }
}
