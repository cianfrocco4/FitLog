//
//  RestTimerAlertPlayer.swift
//  FitLog
//
//  Plays rest-complete haptics and, unless haptics-only is on, either a
//  music-friendly ducked chime or the standard interrupting system alert.
//

import AudioToolbox
import AVFoundation
import Foundation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class RestTimerAlertPlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = RestTimerAlertPlayer()

    private var player: AVAudioPlayer?
    private var sessionActivatedForChime = false
    private var previousSessionConfiguration: RestTimerAudioSessionSnapshot?

    static func playRestComplete(
        defaults: UserDefaults = .standard
    ) {
        var settings = RestTimerAlertPreferences.load(defaults: defaults)
        // UI tests only. Simulator `AVAudioPlayer.prepareToPlay` can deadlock the
        // main actor; production and ordinary simulator launches keep the chime.
        if FitLogUITestLaunch.isUITestingProcess {
            settings.hapticsOnly = true
        }
        shared.play(settings: settings)
    }

    func play(settings: RestTimerAlertSettings) {
        playHaptics()
        let plan = RestTimerAlertPolicy.foregroundPlan(for: settings)
        switch plan.playback {
        case .silent:
            stopChimeAndReleaseSession()
        case .duckedChime:
            playDuckedChime()
        case .standardSystemAlert:
            stopChimeAndReleaseSession()
            AudioServicesPlaySystemSound(1005)
        }
    }

    private func playHaptics() {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        #endif
    }

    private func playDuckedChime() {
        stopChimeAndReleaseSession()
        let session = AVAudioSession.sharedInstance()
        if previousSessionConfiguration == nil {
            previousSessionConfiguration = RestTimerAudioSessionSnapshot(session: session)
        }
        do {
            // `.playback` + mix/duck keeps Spotify and Apple Music running and
            // lowers them only while the chime plays. `.ambient` would also mix,
            // but it respects the silent switch and would hide the rest cue in gyms
            // that keep the ringer off.
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.mixWithOthers, .duckOthers]
            )
            try session.setActive(true)
            sessionActivatedForChime = true
        } catch {
            restorePreviousSessionConfiguration()
            previousSessionConfiguration = nil
            sessionActivatedForChime = false
            return
        }

        do {
            let audioPlayer = try AVAudioPlayer(data: RestTimerChimeGenerator.makeWAVData())
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            player = audioPlayer
            if !audioPlayer.play() {
                stopChimeAndReleaseSession()
            }
        } catch {
            stopChimeAndReleaseSession()
        }
    }

    private func stopChimeAndReleaseSession() {
        player?.stop()
        player = nil
        deactivateSessionIfNeeded()
    }

    private func deactivateSessionIfNeeded() {
        guard sessionActivatedForChime else { return }
        let session = AVAudioSession.sharedInstance()
        let current = RestTimerAudioSessionSnapshot(session: session)
        guard RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(current: current) else {
            // Another owner, such as form-guide playback, reconfigured the
            // shared session while the chime was active. Leave that newer
            // category in place instead of restoring a stale snapshot.
            previousSessionConfiguration = nil
            sessionActivatedForChime = false
            FormGuideAudioSession.reapplyAmbientAfterRestChime()
            return
        }
        do {
            try session.setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        } catch {
            if FormGuideAudioSession.mutedPlaybackIsActive {
                // A muted form-guide player can keep the session active, so
                // deactivation may fail. Switch to ambient mixing instead of
                // leaving music ducked after the chime.
                FormGuideAudioSession.reapplyAmbientAfterRestChime()
                previousSessionConfiguration = nil
                sessionActivatedForChime = false
                return
            }
            // Keep the activation flag and saved snapshot so a later cleanup
            // can retry unducking background music.
            return
        }
        restorePreviousSessionConfiguration()
        previousSessionConfiguration = nil
        sessionActivatedForChime = false
        FormGuideAudioSession.reapplyAmbientAfterRestChime()
    }

    private func restorePreviousSessionConfiguration() {
        guard let previousSessionConfiguration else { return }
        let session = AVAudioSession.sharedInstance()
        guard RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(
            current: RestTimerAudioSessionSnapshot(session: session)
        ) else {
            return
        }
        try? session.setCategory(
            previousSessionConfiguration.category,
            mode: previousSessionConfiguration.mode,
            options: previousSessionConfiguration.categoryOptions
        )
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.player = nil
            self.deactivateSessionIfNeeded()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            self.stopChimeAndReleaseSession()
        }
    }
}

struct RestTimerAudioSessionSnapshot: Equatable {
    var category: AVAudioSession.Category
    var mode: AVAudioSession.Mode
    var categoryOptions: AVAudioSession.CategoryOptions

    init(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        categoryOptions: AVAudioSession.CategoryOptions
    ) {
        self.category = category
        self.mode = mode
        self.categoryOptions = categoryOptions
    }

    init(session: AVAudioSession) {
        self.init(
            category: session.category,
            mode: session.mode,
            categoryOptions: session.categoryOptions
        )
    }
}

enum RestTimerAudioSessionRestorePolicy {
    static let chimeSnapshot = RestTimerAudioSessionSnapshot(
        category: .playback,
        mode: .default,
        categoryOptions: [.mixWithOthers, .duckOthers]
    )

    /// Restore the pre-chime snapshot only while the shared session is still
    /// the ducked chime configuration. A later owner such as form guide may
    /// already have switched to `.ambient`.
    static func shouldRestoreSnapshot(current: RestTimerAudioSessionSnapshot) -> Bool {
        current.category == chimeSnapshot.category
            && current.mode == chimeSnapshot.mode
            && current.categoryOptions.contains(.mixWithOthers)
            && current.categoryOptions.contains(.duckOthers)
    }
}
