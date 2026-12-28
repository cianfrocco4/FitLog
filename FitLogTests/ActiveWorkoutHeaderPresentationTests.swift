//
//  ActiveWorkoutHeaderPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutHeaderPresentationTests {
    @Test func mergedHeader_keepsSingleTitleElapsedOptionalRestOverflowAndFinish() {
        let idle = ActiveWorkoutHeaderPresentation.make(
            workoutTitle: "Upper A",
            elapsedFormatted: "12:34",
            remainingRestSeconds: 0,
            isPaused: false,
            isSheetExpanded: true
        )

        #expect(idle.title == "Upper A")
        #expect(idle.elapsedFormatted == "12:34")
        #expect(idle.restPillText == nil)
        #expect(idle.titleCount == 1)
        #expect(idle.finishCount == 1)
        #expect(idle.overflowCount == 1)
        #expect(idle.finishTitle == "Finish")
        #expect(idle.finishAccessibilityLabel == "Finish workout")
        #expect(idle.overflowAccessibilityLabel == "Workout actions")
        #expect(idle.overflowActions.contains(.discard))
        #expect(idle.overflowActions.contains(.reorder))
        #expect(idle.overflowTitle(for: .discard) == "Discard")
        #expect(idle.overflowTitle(for: .reorder) == "Reorder")
        #expect(idle.showsUnderlyingPlanChrome == false)
        #expect(idle.finishForegroundToken == "primaryText")
        #expect(idle.finishMinimumContrastRatio == 4.5)
        #expect(idle.finishHitTarget == 44)
        #expect(idle.title != "Current Workout")
        #expect(idle.showsStackedRestTimerBar == false)
        #expect(idle.showsRestSkipControls == false)

        let resting = ActiveWorkoutHeaderPresentation.make(
            workoutTitle: "Upper A",
            elapsedFormatted: "12:34",
            remainingRestSeconds: 45,
            isPaused: true,
            isSheetExpanded: true
        )
        #expect(resting.restPillText == "Rest 45s")
        #expect(resting.overflowTitle(for: .pauseResume) == "Resume workout")
        #expect(resting.finishCount == 1)
        #expect(resting.overflowCount == 1)
        #expect(resting.showsStackedRestTimerBar == false)
        #expect(resting.showsRestSkipControls == true)
    }

    @Test func expandedSheet_suppressesUnderlyingPlanChrome() {
        #expect(
            ActiveWorkoutUnderlyingChromePolicy.suppressesUnderlyingPlanChrome(
                isSheetPresented: true,
                isSheetExpanded: true
            )
        )
        #expect(
            !ActiveWorkoutUnderlyingChromePolicy.suppressesUnderlyingPlanChrome(
                isSheetPresented: true,
                isSheetExpanded: false
            )
        )
        #expect(
            !ActiveWorkoutUnderlyingChromePolicy.suppressesUnderlyingPlanChrome(
                isSheetPresented: false,
                isSheetExpanded: true
            )
        )
    }

    @Test func finishLabel_meetsContrastFloorOnCanvasInDarkAndLight() {
        #expect(ActiveWorkoutHeaderPresentation.finishMinimumContrastRatio == 4.5)
        #expect(CarbideToolbarContrast.minimumContrastRatio == 4.5)
        #expect(CarbideHitTarget.minimum == 44)

        let darkCanvas = RGB(11, 15, 20)
        let titanium = RGB(243, 246, 250)
        let lightCanvas = RGB(241, 244, 247)
        let obsidian = RGB(11, 15, 20)

        #expect(contrastRatio(titanium, darkCanvas) >= ActiveWorkoutHeaderPresentation.finishMinimumContrastRatio)
        #expect(contrastRatio(obsidian, lightCanvas) >= ActiveWorkoutHeaderPresentation.finishMinimumContrastRatio)
    }
}

private struct RGB {
    let r: Double
    let g: Double
    let b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r / 255
        self.g = g / 255
        self.b = b / 255
    }
}

private func linearized(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
}

private func relativeLuminance(_ color: RGB) -> Double {
    0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
}

private func contrastRatio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(relativeLuminance(first), relativeLuminance(second))
    let darker = min(relativeLuminance(first), relativeLuminance(second))
    return (lighter + 0.05) / (darker + 0.05)
}
