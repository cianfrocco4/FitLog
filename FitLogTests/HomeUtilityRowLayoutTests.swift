//
//  HomeUtilityRowLayoutTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeUtilityRowLayoutTests {
    @Test func utilityRows_shareALeadingIconColumn() {
        #expect(HomeUtilityRowLayout.leadingIconWidth == 22)
        #expect(HomeUtilityRowLayout.showsLeadingIcon(systemImage: HomeUtilityRowLayout.readinessSystemImage))
        #expect(HomeUtilityRowLayout.showsLeadingIcon(systemImage: HomeUtilityRowLayout.programSystemImage))
        #expect(HomeUtilityRowLayout.programRowSystemImage(hasActiveProgram: true) == "rectangle.stack")
        #expect(HomeUtilityRowLayout.programRowSystemImage(hasActiveProgram: false) == "rectangle.stack.badge.plus")
        #expect(HomeReadinessStripPresentation.make(
            score: nil,
            isLoading: false,
            healthConnectState: .connect
        ).title == "Connect Apple Health")
    }

    @Test func blankIconNames_doNotReserveAnEmptyGutter() {
        #expect(HomeUtilityRowLayout.showsLeadingIcon(systemImage: nil) == false)
        #expect(HomeUtilityRowLayout.showsLeadingIcon(systemImage: "") == false)
        #expect(HomeUtilityRowLayout.showsLeadingIcon(systemImage: "   ") == false)
    }
}
