//
//  FormGuideAudioSession.swift
//  FitLog
//
//  Configures AVAudioSession so muted form-guide playback never interrupts background music.
//

import AVFoundation

enum FormGuideAudioSession {
    private static var activePlaybackOwners: Set<ObjectIdentifier> = []

    /// Use `.ambient` + `.mixWithOthers` so AVPlayer does not take over the audio route.
    /// Re-applies when the shared session is stale, but never while a rest chime owns
    /// `.playback` + ducking.
    static func activateForMutedVideoPlayback(owner: ObjectIdentifier) {
        activePlaybackOwners.insert(owner)
        applyAmbientIfNeeded(allowDuringRestChime: false)
    }

    /// Called when one form-guide player tears down. Other live players keep
    /// muted-playback ownership so rest-chime cleanup can still restore ambient.
    static func mutedPlaybackDidStop(owner: ObjectIdentifier) {
        activePlaybackOwners.remove(owner)
    }

    /// After a rest chime releases the shared session, restore ambient mixing if
    /// any form-guide video is still playing.
    static func reapplyAmbientAfterRestChime() {
        guard mutedPlaybackIsActive else { return }
        applyAmbientIfNeeded(allowDuringRestChime: true)
    }

    static var mutedPlaybackIsActive: Bool { !activePlaybackOwners.isEmpty }

    static var activePlaybackOwnerCount: Int { activePlaybackOwners.count }

    static func activePlaybackOwnersContain(_ owner: ObjectIdentifier) -> Bool {
        activePlaybackOwners.contains(owner)
    }

    private static func applyAmbientIfNeeded(allowDuringRestChime: Bool) {
        let session = AVAudioSession.sharedInstance()
        let current = RestTimerAudioSessionSnapshot(session: session)
        let shouldApply = allowDuringRestChime
            ? FormGuideAudioSessionPolicy.shouldReapplyAfterRestChime(
                isMutedPlaybackActive: mutedPlaybackIsActive,
                current: current
            )
            : FormGuideAudioSessionPolicy.shouldApplyAmbient(current: current)
        guard shouldApply else { return }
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
        return !isAmbientMixing(current)
    }

    static func shouldReapplyAfterRestChime(
        isMutedPlaybackActive: Bool,
        current: RestTimerAudioSessionSnapshot
    ) -> Bool {
        isMutedPlaybackActive && !isAmbientMixing(current)
    }

    private static func isAmbientMixing(_ current: RestTimerAudioSessionSnapshot) -> Bool {
        current.category == .ambient
            && current.mode == .default
            && current.categoryOptions.contains(.mixWithOthers)
    }
}
