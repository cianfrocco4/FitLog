//
//  FormGuideAudioSession.swift
//  FitLog
//
//  Configures AVAudioSession so muted form-guide playback never interrupts background music.
//

import AVFoundation

enum FormGuideAudioSession {
    /// Use `.ambient` + `.mixWithOthers` so AVPlayer does not take over the audio route.
    /// Re-applies when the shared session is stale, but never while a rest chime owns
    /// `.playback` + ducking.
    static func activateForMutedVideoPlayback() {
        let session = AVAudioSession.sharedInstance()
        let current = RestTimerAudioSessionSnapshot(session: session)
        guard FormGuideAudioSessionPolicy.shouldApplyAmbient(current: current) else { return }
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        } catch {
            // Best-effort; playback remains muted regardless.
        }
    }
}

enum FormGuideAudioSessionPolicy {
    static func shouldApplyAmbient(current: RestTimerAudioSessionSnapshot) -> Bool {
        if RestTimerAudioSessionRestorePolicy.shouldRestoreSnapshot(current: current) {
            return false
        }
        let alreadyAmbient = current.category == .ambient
            && current.mode == .default
            && current.categoryOptions.contains(.mixWithOthers)
        return !alreadyAmbient
    }
}
