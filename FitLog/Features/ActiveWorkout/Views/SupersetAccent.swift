//
//  SupersetAccent.swift
//  FitLog
//
//  Color-coded A/B/C accents for persistent superset groups.
//

import SwiftUI

enum SupersetAccent {
    static func color(forGroupKey key: String) -> Color {
        let palette: [Color] = [
            Color.blue,
            Color.purple,
            Color.teal,
            Color.indigo,
            Color.pink
        ]
        let hash = key.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return palette[abs(hash) % palette.count]
    }

    static func color(for log: ExerciseLog, in session: WorkoutSession) -> Color? {
        guard let key = SupersetPairing.groupKey(for: log, in: session) else { return nil }
        return color(forGroupKey: key)
    }
}
