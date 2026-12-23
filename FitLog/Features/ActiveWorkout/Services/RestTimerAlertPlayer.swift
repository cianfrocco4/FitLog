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
        sessionActivatedForChime = false
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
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
