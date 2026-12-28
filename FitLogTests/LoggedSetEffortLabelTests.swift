//
//  LoggedSetEffortLabelTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct LoggedSetEffortLabelTests {
    @Test func loggedSetEffort_rendersRIRWhenPreferredAndRPEOtherwise() {
        #expect(LoggedSetEffortLabel.text(storedRPE: 8, style: .rpe) == "RPE 8")
        #expect(LoggedSetEffortLabel.text(storedRPE: 8, style: .rir) == "RIR 2")
        #expect(LoggedSetEffortLabel.text(storedRPE: 8.5, style: .rpe) == "RPE 8.5")
        #expect(LoggedSetEffortLabel.text(storedRPE: 8.5, style: .rir) == "RIR 1.5")
        #expect(LoggedSetEffortLabel.text(storedRPE: nil, style: .rir) == nil)
        #expect(EffortInputStyle.rir.label == "RIR")
        #expect(EffortInputStyle.rpe.label == "RPE")
    }
}
