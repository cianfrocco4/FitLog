//
//  LoggedSetRestCopyTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite
struct LoggedSetRestCopyTests {
    @Test func compact_matchesRestBarMinuteAndSecondStyleWithoutRestPrefix() {
        #expect(LoggedSetRestCopy.compact(seconds: 0) == "—")
        #expect(LoggedSetRestCopy.compact(seconds: -5) == "—")
        #expect(LoggedSetRestCopy.compact(seconds: 45) == "45s")
        #expect(LoggedSetRestCopy.compact(seconds: 70) == "1:10")
        #expect(LoggedSetRestCopy.compact(seconds: 90) == "1:30")
        #expect(LoggedSetRestCopy.compact(seconds: 600) == "10:00")
        #expect(!LoggedSetRestCopy.compact(seconds: 90).contains("Rest:"))
        #expect(!LoggedSetRestCopy.compact(seconds: 90).contains("90s"))
    }

    @Test func accessibilityLabel_speaksMinutesAndSeconds() {
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 0) == nil)
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 1) == "1 second rest")
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 45) == "45 seconds rest")
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 60) == "1 minute rest")
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 70) == "1 minute, 10 seconds rest")
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 120) == "2 minutes rest")
        #expect(LoggedSetRestCopy.accessibilityLabel(seconds: 121) == "2 minutes, 1 second rest")
    }
}
