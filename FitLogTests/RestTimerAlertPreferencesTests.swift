//
//  RestTimerAlertPreferencesTests.swift
//  FitLogTests
//

import AVFoundation
import Foundation
import Testing
import UserNotifications
@testable import FitLog

@Suite(.serialized)
struct RestTimerAlertPreferencesTests {
    @Test func missingKeysUseMusicFriendlyDefaults() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = RestTimerAlertPreferences.load(defaults: defaults)
        #expect(settings.dontInterruptAudio == true)
        #expect(settings.hapticsOnly == false)
        #expect(settings == .default)
    }

    @Test func persistedValuesRoundTripThroughUserDefaults() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        RestTimerAlertPreferences.save(
            RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: true),
            defaults: defaults
        )

        let reloaded = RestTimerAlertPreferences.load(defaults: defaults)
        #expect(reloaded.dontInterruptAudio == false)
        #expect(reloaded.hapticsOnly == true)
        #expect(defaults.object(forKey: RestTimerAlertPreferences.dontInterruptAudioKey) as? Bool == false)
        #expect(defaults.object(forKey: RestTimerAlertPreferences.hapticsOnlyKey) as? Bool == true)
    }

    @Test func independentSettersDoNotClobberTheOtherPreference() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        RestTimerAlertPreferences.setDontInterruptAudio(false, defaults: defaults)
        #expect(RestTimerAlertPreferences.load(defaults: defaults).dontInterruptAudio == false)
        #expect(RestTimerAlertPreferences.load(defaults: defaults).hapticsOnly == false)

        RestTimerAlertPreferences.setHapticsOnly(true, defaults: defaults)
        let settings = RestTimerAlertPreferences.load(defaults: defaults)
        #expect(settings.dontInterruptAudio == false)
        #expect(settings.hapticsOnly == true)
    }

    @Test func foregroundMappingAlwaysKeepsHapticsAndHonorsAudioModes() {
        let musicFriendly = RestTimerAlertPolicy.foregroundPlan(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: false)
        )
        #expect(musicFriendly.playback == .duckedChime)
        #expect(musicFriendly.playsHaptics)
        #expect(musicFriendly.usesPlaybackCategory)
        #expect(musicFriendly.mixesWithOthers)
        #expect(musicFriendly.ducksOthers)
        #expect(musicFriendly.notifiesOthersOnDeactivation)

        let standard = RestTimerAlertPolicy.foregroundPlan(
            for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: false)
        )
        #expect(standard.playback == .standardSystemAlert)
        #expect(standard.playsHaptics)
        #expect(!standard.usesPlaybackCategory)
        #expect(!standard.mixesWithOthers)
        #expect(!standard.ducksOthers)
        #expect(!standard.notifiesOthersOnDeactivation)

        let hapticsOnlyMusicFriendly = RestTimerAlertPolicy.foregroundPlan(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: true)
        )
        #expect(hapticsOnlyMusicFriendly.playback == .silent)
        #expect(hapticsOnlyMusicFriendly.playsHaptics)
        #expect(!hapticsOnlyMusicFriendly.usesPlaybackCategory)

        let hapticsOnlyStandard = RestTimerAlertPolicy.foregroundPlan(
            for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: true)
        )
        #expect(hapticsOnlyStandard.playback == .silent)
        #expect(hapticsOnlyStandard.playsHaptics)
    }

    @Test func backgroundNotificationSoundStaysSilentWhenMusicMustContinue() {
        #expect(
            RestTimerAlertPolicy.backgroundNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: false)
            ) == .silent
        )
        #expect(
            RestTimerAlertPolicy.backgroundNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: true)
            ) == .silent
        )
        #expect(
            RestTimerAlertPolicy.backgroundNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: true)
            ) == .silent
        )
        #expect(
            RestTimerAlertPolicy.backgroundNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: false)
            ) == .systemDefault
        )

        #expect(
            RestTimerAlertPolicy.unNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: false)
            ) == nil
        )
        #expect(
            RestTimerAlertPolicy.unNotificationSound(
                for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: false)
            ) == UNNotificationSound.default
        )
    }

    @Test func sharedNotificationHelperReadsTheSamePersistedPreferences() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(RestTimerNotification.restCompleteSound(defaults: defaults) == nil)

        RestTimerAlertPreferences.save(
            RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: false),
            defaults: defaults
        )
        #expect(RestTimerNotification.restCompleteSound(defaults: defaults) == UNNotificationSound.default)

        RestTimerAlertPreferences.setHapticsOnly(true, defaults: defaults)
        #expect(RestTimerNotification.restCompleteSound(defaults: defaults) == nil)
        #expect(RestTimerAlertPolicy.unNotificationSound(defaults: defaults) == nil)
    }

    @Test func inMemoryChimeWAVIsValidAndPlayable() throws {
        let data = RestTimerChimeGenerator.makeWAVData()
        #expect(!data.isEmpty)
        #expect(RestTimerChimeGenerator.isValidWAV(data))
        #expect(RestTimerChimeGenerator.durationSeconds(of: data) > 0.2)
        #expect(RestTimerChimeGenerator.durationSeconds(of: data) < 0.5)
        #expect(RestTimerChimeGenerator.makePCMSamples().count == RestTimerChimeGenerator.expectedSampleCount)
        #expect(RestTimerChimeGenerator.makePCMSamples().contains { $0 != 0 })

        let player = try AVAudioPlayer(data: data)
        #expect(player.duration > 0.2)
        #expect(player.duration < 0.5)
        #expect(player.prepareToPlay())
    }

    @Test func settingsPresentationDisablesDontInterruptWhenHapticsOnly() {
        #expect(RestTimerAlertSettingsPresentation.isDontInterruptAudioEnabled(hapticsOnly: false))
        #expect(!RestTimerAlertSettingsPresentation.isDontInterruptAudioEnabled(hapticsOnly: true))
        let hapticsCaption = RestTimerAlertSettingsPresentation.footerCaption(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: true)
        )
        #expect(hapticsCaption.localizedCaseInsensitiveContains("muted"))
        #expect(hapticsCaption.localizedCaseInsensitiveContains("haptics"))
        let musicCaption = RestTimerAlertSettingsPresentation.footerCaption(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: false)
        )
        #expect(musicCaption.localizedCaseInsensitiveContains("background"))
        #expect(musicCaption.localizedCaseInsensitiveContains("silent"))
    }

    private func makeSuite() -> (UserDefaults, String) {
        let suite = "fitlog.tests.restTimerAlerts.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }
}
