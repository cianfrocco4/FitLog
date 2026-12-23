//
//  FormGuideAudioSession.swift
//  FitLog
//
//  Configures AVAudioSession so muted form-guide playback never interrupts background music.
//

import AVFoundation

enum FormGuideAudioSession {
    /// Re-applies `.ambient` + `.mixWithOthers` so AVPlayer does not take over the audio route.
    /// Called on every muted playback start because another feature may have changed the
    /// shared session since the last form-guide configuration.
    static func activateForMutedVideoPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        } catch {
            // Best-effort; playback remains muted regardless.
        }
    }
}
