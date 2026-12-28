//
//  ActiveWorkoutHeaderRestBarLayoutTests.swift
//  FitLogTests
//
//  Guardrails for the Active Workout header: elapsed and rest labels stay
//  on one line, and rest countdown + −15 / +15 / Skip share one bar.
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutHeaderRestBarLayoutTests {
    @Test func elapsedAndRestFormatting_staySingleLineForHourAndMinuteCountdowns() {
        let elapsed = ActiveWorkoutTimerIsolation.formatElapsed(seconds: 26_033)
        #expect(elapsed == "7:13:53")
        #expect(!elapsed.contains("\n"))
        #expect(!elapsed.contains("\r"))

        let minuteRest = ActiveWorkoutTimerIsolation.restPillText(remainingSeconds: 70)
        #expect(minuteRest == "Rest 1:10")
        #expect(!(minuteRest ?? "").contains("\n"))

        let shortRest = ActiveWorkoutTimerIsolation.restPillText(remainingSeconds: 45)
        #expect(shortRest == "Rest 45s")
        #expect(!(shortRest ?? "").contains("\n"))
        #expect(!(shortRest ?? "").contains("\r"))

        let headerRest = ActiveWorkoutHeaderPresentation.make(
            workoutTitle: "Upper A",
            elapsedFormatted: elapsed,
            remainingRestSeconds: 70,
            isPaused: false,
            isSheetExpanded: true
        )
        #expect(headerRest.elapsedFormatted == "7:13:53")
        #expect(headerRest.restPillText == "Rest 1:10")
        #expect(!(headerRest.restPillText ?? "").contains("\n"))
        #expect(headerRest.showsStackedRestTimerBar == false)
        #expect(headerRest.showsRestSkipControls == true)
    }

    @Test func headerAndIsolatedTimers_keepSingleLineTimersAndUnifiedRestBar() throws {
        guard let header = try sourceFile("FitLog/Features/ActiveWorkout/Views/ActiveWorkoutMergedHeader.swift") else {
            return
        }
        guard let leaves = try sourceFile("FitLog/Features/ActiveWorkout/Views/IsolatedWorkoutTimerViews.swift") else {
            return
        }

        for source in [header, leaves] {
            #expect(source.contains(".lineLimit(1)"))
            #expect(source.contains(".fixedSize(horizontal: true, vertical: false)"))
            #expect(source.contains(".monospacedDigit()"))
            #expect(source.contains(".minimumScaleFactor(0.85)"))
        }

        #expect(header.contains("IsolatedElapsedTimerText"))
        #expect(header.contains("IsolatedRestTimerPill"))
        #expect(header.contains("fitlog.workout.skipRest") || header.contains("activeWorkoutSkipRest"))
        #expect(header.contains(".carbideTapTarget()"))
        #expect(header.contains("CarbideSpacing"))
        #expect(header.contains("CarbideRadius"))
        #expect(header.contains("Spacer(minLength: CarbideSpacing.sm)"))

        let headerStacks = hstackBodies(in: header)
        #expect(
            headerStacks.contains { stack in
                stack.contains("IsolatedElapsedTimerText") && stack.contains("IsolatedRestTimerPill")
            } == false
        )
        #expect(
            headerStacks.contains { stack in
                stack.contains("IsolatedRestTimerPill")
                    && stack.contains("−15")
                    && stack.contains("+15")
                    && stack.contains("Skip")
            }
        )

        let leafElapsed = typeBody(named: "IsolatedElapsedTimerText", in: leaves)
        let leafRest = typeBody(named: "IsolatedRestTimerPill", in: leaves)
        for leaf in [leafElapsed, leafRest] {
            #expect(leaf.contains(".lineLimit(1)"))
            #expect(leaf.contains(".fixedSize(horizontal: true, vertical: false)"))
            #expect(leaf.contains(".monospacedDigit()"))
            #expect(leaf.contains(".minimumScaleFactor(0.85)"))
        }
        #expect(!leafRest.contains("Capsule()"))
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        // Xcode Cloud can run tests without the source checkout beside #filePath.
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func hstackBodies(in source: String) -> [String] {
        var bodies: [String] = []
        var searchStart = source.startIndex
        while let range = source.range(of: "HStack", range: searchStart..<source.endIndex) {
            guard let open = source[range.lowerBound...].firstIndex(of: "{") else { break }
            if let close = matchingBrace(in: source, open: open) {
                bodies.append(String(source[open...close]))
                searchStart = source.index(after: close)
            } else {
                break
            }
        }
        return bodies
    }

    private func typeBody(named name: String, in source: String) -> String {
        guard let start = source.range(of: "struct \(name)") else { return "" }
        guard let open = source[start.lowerBound...].firstIndex(of: "{") else { return "" }
        guard let close = matchingBrace(in: source, open: open) else { return "" }
        return String(source[open...close])
    }

    private func matchingBrace(in source: String, open: String.Index) -> String.Index? {
        var depth = 0
        var index = open
        while index < source.endIndex {
            let character = source[index]
            if character == "{" {
                depth += 1
            } else if character == "}" {
                depth -= 1
                if depth == 0 { return index }
            }
            index = source.index(after: index)
        }
        return nil
    }
}
