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
        #expect(
            RestTimerAlertSettingsPresentation.hapticsOnlySoundMutedCaption
                == "Alert sound is muted. In the app, rest complete uses haptics only. In the background, the rest notification arrives as a silent banner without sound or vibration."
        )
        #expect(
            RestTimerAlertSettingsPresentation.musicFriendlyBackgroundCaption
                == "When Carbide is in the background, the rest notification arrives as a silent banner without sound or vibration so Spotify and Apple Music keep playing. iOS notification sounds cannot duck other audio."
        )
        #expect(
            RestTimerAlertSettingsPresentation.hapticsAlwaysCaption
                == "In-app rest-timer haptics fire in every mode. Background notifications include sound and vibration only when Don't interrupt audio and Haptics only are both off."
        )

        let hapticsCaption = RestTimerAlertSettingsPresentation.footerCaption(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: true)
        )
        #expect(hapticsCaption.contains(RestTimerAlertSettingsPresentation.hapticsOnlySoundMutedCaption))
        #expect(hapticsCaption.contains(RestTimerAlertSettingsPresentation.hapticsAlwaysCaption))
        #expect(hapticsCaption.localizedCaseInsensitiveContains("silent banner"))
        #expect(hapticsCaption.localizedCaseInsensitiveContains("in-app"))

        let musicCaption = RestTimerAlertSettingsPresentation.footerCaption(
            for: RestTimerAlertSettings(dontInterruptAudio: true, hapticsOnly: false)
        )
        #expect(musicCaption.contains(RestTimerAlertSettingsPresentation.musicFriendlyBackgroundCaption))
        #expect(musicCaption.contains(RestTimerAlertSettingsPresentation.hapticsAlwaysCaption))
        #expect(musicCaption.localizedCaseInsensitiveContains("without sound or vibration"))

        let standardCaption = RestTimerAlertSettingsPresentation.footerCaption(
            for: RestTimerAlertSettings(dontInterruptAudio: false, hapticsOnly: false)
        )
        #expect(standardCaption.contains(RestTimerAlertSettingsPresentation.hapticsAlwaysCaption))
        #expect(standardCaption.localizedCaseInsensitiveContains("sound and vibration only when"))
    }

    @Test func audioSessionSnapshotCapturesCategoryModeAndOptions() {
        let snapshot = RestTimerAudioSessionSnapshot(
            category: .ambient,
            mode: .default,
            categoryOptions: [.mixWithOthers]
        )
        #expect(snapshot.category == .ambient)
        #expect(snapshot.mode == .default)
        #expect(snapshot.categoryOptions == [.mixWithOthers])
        #expect(
            snapshot != RestTimerAudioSessionSnapshot(
                category: .playback,
                mode: .default,
                categoryOptions: [.mixWithOthers, .duckOthers]
            )
        )
    }

    @Test func audioSessionRestoreSkipsWhenFormGuideAlreadyReconfiguredAmbient() {
        #expect(
            RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(
                current: RestTimerAudioSessionRestorePolicy.chimeSnapshot
            )
        )
        #expect(
            !RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(
                current: RestTimerAudioSessionSnapshot(
                    category: .ambient,
                    mode: .default,
                    categoryOptions: [.mixWithOthers]
                )
            )
        )
        #expect(
            !RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(
                current: RestTimerAudioSessionSnapshot(
                    category: .soloAmbient,
                    mode: .default,
                    categoryOptions: []
                )
            )
        )
    }

    @Test func formGuideDoesNotOverrideActiveRestChimeSession() {
        #expect(
            !FormGuideAudioSessionPolicy.shouldApplyAmbient(
                current: RestTimerAudioSessionRestorePolicy.chimeSnapshot
            )
        )
        #expect(
            !FormGuideAudioSessionPolicy.shouldApplyAmbient(
                current: RestTimerAudioSessionSnapshot(
                    category: .ambient,
                    mode: .default,
                    categoryOptions: [.mixWithOthers]
                )
            )
        )
        #expect(
            FormGuideAudioSessionPolicy.shouldApplyAmbient(
                current: RestTimerAudioSessionSnapshot(
                    category: .soloAmbient,
                    mode: .default,
                    categoryOptions: []
                )
            )
        )
        #expect(
            FormGuideAudioSessionPolicy.shouldReapplyAfterRestChime(
                isMutedPlaybackActive: true,
                current: RestTimerAudioSessionSnapshot(
                    category: .soloAmbient,
                    mode: .default,
                    categoryOptions: []
                )
            )
        )
        #expect(
            FormGuideAudioSessionPolicy.shouldReapplyAfterRestChime(
                isMutedPlaybackActive: true,
                current: RestTimerAudioSessionRestorePolicy.chimeSnapshot
            )
        )
        #expect(
            !FormGuideAudioSessionPolicy.shouldReapplyAfterRestChime(
                isMutedPlaybackActive: false,
                current: RestTimerAudioSessionSnapshot(
                    category: .soloAmbient,
                    mode: .default,
                    categoryOptions: []
                )
            )
        )
    }

    @Test func formGuidePlaybackOwnershipSurvivesSiblingPlayerTeardown() {
        let first = NSObject()
        let second = NSObject()
        let firstOwner = ObjectIdentifier(first)
        let secondOwner = ObjectIdentifier(second)

        FormGuideAudioSession.activateForMutedVideoPlayback(owner: firstOwner)
        FormGuideAudioSession.activateForMutedVideoPlayback(owner: secondOwner)
        #expect(FormGuideAudioSession.activePlaybackOwnerCount >= 2)
        #expect(FormGuideAudioSession.mutedPlaybackIsActive)

        FormGuideAudioSession.mutedPlaybackDidStop(owner: firstOwner)
        #expect(FormGuideAudioSession.mutedPlaybackIsActive)

        FormGuideAudioSession.mutedPlaybackDidStop(owner: secondOwner)
        #expect(!FormGuideAudioSession.activePlaybackOwnersContain(firstOwner))
        #expect(!FormGuideAudioSession.activePlaybackOwnersContain(secondOwner))
    }

    private func makeSuite() -> (UserDefaults, String) {
        let suite = "fitlog.tests.restTimerAlerts.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }
}
