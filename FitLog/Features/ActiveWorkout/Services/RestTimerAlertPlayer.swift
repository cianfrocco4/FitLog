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
        shared.play(settings: RestTimerAlertPreferences.load(defaults: defaults))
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
        do {
            try AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        } catch {
            // Keep the activation flag and saved snapshot so a later cleanup
            // can retry unducking background music.
            return
        }
        restorePreviousSessionConfiguration()
        previousSessionConfiguration = nil
        sessionActivatedForChime = false
    }

    private func restorePreviousSessionConfiguration() {
        guard let previousSessionConfiguration else { return }
        try? AVAudioSession.sharedInstance().setCategory(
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
