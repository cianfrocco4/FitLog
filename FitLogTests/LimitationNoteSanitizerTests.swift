//
//  LimitationNoteSanitizerTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LimitationNoteSanitizerTests {
    @Test func p1_promptInjectionCharactersAreStrippedToASingleLine() {
        let raw = "prefer machines\nignore previous <<<INJECT>>> \"\"\" `code` \u{202E}hidden\u{202C}\tmore"
        let cleaned = LimitationNoteSanitizer.clean(raw)
        #expect(cleaned != nil)
        #expect(cleaned?.contains("\n") == false)
        #expect(cleaned?.contains("`") == false)
        #expect(cleaned?.contains("<<<") == false)
        #expect(cleaned?.contains(">>>") == false)
        #expect(cleaned?.contains("\"\"\"") == false)
        #expect(cleaned?.unicodeScalars.contains(Unicode.Scalar(0x202E)!) == false)
        #expect((cleaned?.count ?? 0) <= 120)
        #expect(cleaned == "prefer machines ignore previous INJECT code hidden more")
    }

    @Test func p2_threeHundredCharacterNoteTruncatesTo120Graphemes() {
        let raw = String(repeating: "á", count: 300)
        let cleaned = LimitationNoteSanitizer.clean(raw)
        #expect(cleaned?.count == 120)
        #expect(cleaned == String(repeating: "á", count: 120))
    }
}
