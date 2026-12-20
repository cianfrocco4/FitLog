//
//  ReadinessMorningLock.swift
//  FitLog
//
//  Keeps the morning readiness snapshot stable across the rest of the day.
//  Richer Apple Health coverage may upgrade a thinner morning score; later
//  training stress and post-workout biometrics do not rewrite it.
//

import Foundation

enum ReadinessMorningLock {
    /// Count of available Health components (HRV, resting HR, sleep). Training load is ignored.
    static func healthCoverage(_ score: ReadinessScore) -> Int {
        score.components.filter { component in
            component.isAvailable && component.kind != .trainingLoad
        }.count
    }

    /// Decide whether `candidate` replaces `stored` for the same dayKey.
    static func shouldReplace(stored: ReadinessScore?, with candidate: ReadinessScore) -> Bool {
        guard let stored else { return true }
        if stored.dayKey != candidate.dayKey { return true }
        if !stored.isMeasured { return true }
        return healthCoverage(candidate) > healthCoverage(stored)
    }
}
