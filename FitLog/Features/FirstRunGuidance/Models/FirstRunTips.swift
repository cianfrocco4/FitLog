//
//  FirstRunTips.swift
//  FitLog
//
//  TipKit tips for the first-workout sequence and first tab visits.
//

import SwiftUI
import TipKit

enum FirstRunTipEvents {
    static let workoutStarted = Tips.Event(id: "carbide.firstRun.workoutStarted")
    static let firstSetLogged = Tips.Event(id: "carbide.firstRun.firstSetLogged")
    static let restBarSeen = Tips.Event(id: "carbide.firstRun.restBarSeen")
    static let workoutFinished = Tips.Event(id: "carbide.firstRun.workoutFinished")
}

struct FirstRunStartWorkoutTip: Tip {
    var id: String { "carbide.firstRun.startFirstWorkout.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.startTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.startMessage) }
    var image: Image? { Image(systemName: "play.fill") }

    @Parameter
    static var isEligible: Bool = false

    @Parameter
    static var workoutStarted: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
        #Rule(Self.$workoutStarted) { $0 == false }
    }
}

struct FirstRunLogSetTip: Tip {
    var id: String { "carbide.firstRun.logFirstSet.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.logSetTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.logSetMessage) }
    var image: Image? { Image(systemName: "checkmark.circle") }

    @Parameter
    static var isEligible: Bool = false

    @Parameter
    static var workoutStarted: Bool = false

    @Parameter
    static var firstSetLogged: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
        #Rule(Self.$workoutStarted) { $0 == true }
        #Rule(Self.$firstSetLogged) { $0 == false }
    }
}

struct FirstRunRestBarTip: Tip {
    var id: String { "carbide.firstRun.restBar.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.restTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.restMessage) }
    var image: Image? { Image(systemName: "timer") }

    @Parameter
    static var isEligible: Bool = false

    @Parameter
    static var firstSetLogged: Bool = false

    @Parameter
    static var restBarSeen: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
        #Rule(Self.$firstSetLogged) { $0 == true }
        #Rule(Self.$restBarSeen) { $0 == false }
    }
}

struct FirstRunFinishWorkoutTip: Tip {
    var id: String { "carbide.firstRun.finishWorkout.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.finishTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.finishMessage) }
    var image: Image? { Image(systemName: "flag.checkered") }

    @Parameter
    static var isEligible: Bool = false

    @Parameter
    static var firstSetLogged: Bool = false

    @Parameter
    static var workoutFinished: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
        #Rule(Self.$firstSetLogged) { $0 == true }
        #Rule(Self.$workoutFinished) { $0 == false }
    }
}

struct FirstRunHomeTabTip: Tip {
    var id: String { "carbide.firstRun.homeTab.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.homeTabTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.homeTabMessage) }
    var image: Image? { Image(systemName: "house") }

    @Parameter
    static var isEligible: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}

struct FirstRunPlanTabTip: Tip {
    var id: String { "carbide.firstRun.planTab.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.planTabTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.planTabMessage) }
    var image: Image? { Image(systemName: "calendar") }

    @Parameter
    static var isEligible: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}

struct FirstRunHistoryTabTip: Tip {
    var id: String { "carbide.firstRun.historyTab.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.historyTabTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.historyTabMessage) }
    var image: Image? { Image(systemName: "chart.bar") }

    @Parameter
    static var isEligible: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}

struct FirstRunCoachTabTip: Tip {
    var id: String { "carbide.firstRun.coachTab.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.coachTabTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.coachTabMessage) }
    var image: Image? { Image(systemName: "bubble.left.and.bubble.right") }

    @Parameter
    static var isEligible: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}

struct FirstRunMoreTabTip: Tip {
    var id: String { "carbide.firstRun.moreTab.\(FirstRunTipsRuntime.generation)" }
    var title: Text { Text(FirstRunGuidanceCopy.moreTabTitle) }
    var message: Text? { Text(FirstRunGuidanceCopy.moreTabMessage) }
    var image: Image? { Image(systemName: "ellipsis.circle") }

    @Parameter
    static var isEligible: Bool = false

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }
}
