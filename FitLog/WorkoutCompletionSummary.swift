//
//  WorkoutCompletionSummary.swift
//  FitLog
//

import SwiftUI

// MARK: - Summary model

struct WorkoutCompletionExerciseLine: Equatable, Identifiable {
    let id: UUID
    let exerciseName: String
    let workingSetCount: Int
    let volumePounds: Double
    /// Sets in this session where at least one new PR was detected for that set.
    let newPRSetCount: Int
    /// Non-nil for cardio rows (duration/distance summary instead of volume).
    let cardioSummary: String?
    /// Working + timed sets. Falls back to `workingSetCount` when a caller omits it.
    let completedSetCount: Int
    /// Heaviest working-set load in stored pounds. Nil for cardio, timed, or empty rows.
    let topSetWeightPounds: Double?
    /// Reps on the captured top set. Nil when the top set is timed or missing.
    let topSetReps: Int?
    /// Longest timed hold in seconds. Nil unless the exercise was timed-only.
    let topSetDurationSeconds: Int?

    init(
        id: UUID = UUID(),
        exerciseName: String,
        workingSetCount: Int,
        volumePounds: Double,
        newPRSetCount: Int,
        cardioSummary: String? = nil,
        completedSetCount: Int? = nil,
        topSetWeightPounds: Double? = nil,
        topSetReps: Int? = nil,
        topSetDurationSeconds: Int? = nil
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.workingSetCount = workingSetCount
        self.volumePounds = volumePounds
        self.newPRSetCount = newPRSetCount
        self.cardioSummary = cardioSummary
        self.completedSetCount = completedSetCount ?? workingSetCount
        self.topSetWeightPounds = topSetWeightPounds
        self.topSetReps = topSetReps
        self.topSetDurationSeconds = topSetDurationSeconds
    }
}

struct WorkoutCompletionSummary: Equatable, Identifiable {
    let id: UUID
    let workoutName: String
    let durationSeconds: Int
    let totalSets: Int
    let totalVolumePounds: Double
    let exercisesWithSets: Int
    let totalResolvedExercises: Int
    let personalRecordCount: Int
    /// Ordered like the workout; excludes empty and slot placeholders.
    let exerciseBreakdown: [WorkoutCompletionExerciseLine]
    /// Human-readable PR lines for this session (deduped by exercise + PR kind).
    let personalRecordHighlights: [String]
    let totalCardioDurationSeconds: Int
    let totalCardioDistanceMeters: Double
    let cardioSegmentCount: Int
    /// Session end. Nil omits the date on the share card.
    let completedAt: Date?
    /// Workout-day streak from the same counters as `homeProgressSummary`, including this session.
    let dayStreak: Int
    /// Workout-week consistency streak from the same counters, including this session.
    let weekStreak: Int
    /// Today's readiness, when one was already stored. Never drawn unless the user opts in.
    let readinessScore: Int?
    /// First PR set for the celebration card. Nil when this workout has no usable highlight.
    let prHero: ShareCardPRHero?

    init(
        id: UUID,
        workoutName: String,
        durationSeconds: Int,
        totalSets: Int,
        totalVolumePounds: Double,
        exercisesWithSets: Int,
        totalResolvedExercises: Int,
        personalRecordCount: Int,
        exerciseBreakdown: [WorkoutCompletionExerciseLine],
        personalRecordHighlights: [String],
        totalCardioDurationSeconds: Int,
        totalCardioDistanceMeters: Double,
        cardioSegmentCount: Int,
        completedAt: Date? = nil,
        dayStreak: Int = 0,
        weekStreak: Int = 0,
        readinessScore: Int? = nil,
        prHero: ShareCardPRHero? = nil
    ) {
        self.id = id
        self.workoutName = workoutName
        self.durationSeconds = durationSeconds
        self.totalSets = totalSets
        self.totalVolumePounds = totalVolumePounds
        self.exercisesWithSets = exercisesWithSets
        self.totalResolvedExercises = totalResolvedExercises
        self.personalRecordCount = personalRecordCount
        self.exerciseBreakdown = exerciseBreakdown
        self.personalRecordHighlights = personalRecordHighlights
        self.totalCardioDurationSeconds = totalCardioDurationSeconds
        self.totalCardioDistanceMeters = totalCardioDistanceMeters
        self.cardioSegmentCount = cardioSegmentCount
        self.completedAt = completedAt
        self.dayStreak = dayStreak
        self.weekStreak = weekStreak
        self.readinessScore = ShareCardReadiness.normalized(readinessScore)
        self.prHero = prHero
    }

    var hasShareableReadiness: Bool {
        ShareCardReadiness.displayedScore(optIn: true, score: readinessScore) != nil
    }

    var durationFormatted: String {
        let h = durationSeconds / 3600
        let m = (durationSeconds % 3600) / 60
        let s = durationSeconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    func shareLines(displayUnit: WeightDisplayUnit) -> String {
        let vol = WeightStoreConversion.displayValue(storedPounds: totalVolumePounds, unit: displayUnit)
        let unit = displayUnit.shortLabel
        var lines: [String] = [
            "\(AppBrand.name) — \(workoutName)",
            "Duration: \(durationFormatted)",
            "Working sets: \(totalSets)",
            "Volume: \(String(format: "%.0f", vol)) \(unit)",
            "Exercises: \(exercisesWithSets)/\(totalResolvedExercises)"
        ]
        if personalRecordCount > 0 {
            lines.append("Personal records (sets): \(personalRecordCount)")
        }
        if !personalRecordHighlights.isEmpty {
            lines.append("")
            lines.append("PR highlights:")
            for h in personalRecordHighlights.prefix(12) {
                lines.append("• \(h)")
            }
        }
        if !exerciseBreakdown.isEmpty {
            lines.append("")
            lines.append("By exercise:")
            for row in exerciseBreakdown {
                var part = "• \(row.exerciseName)"
                if let cardio = row.cardioSummary {
                    part += " — \(cardio)"
                } else {
                    let v = WeightStoreConversion.displayValue(storedPounds: row.volumePounds, unit: displayUnit)
                    let volStr = v == floor(v) ? "\(Int(v))" : String(format: "%.1f", v)
                    part += " — \(row.workingSetCount) sets · \(volStr) \(unit)"
                }
                if row.newPRSetCount > 0 {
                    part += " · \(row.newPRSetCount) PR set\(row.newPRSetCount == 1 ? "" : "s")"
                }
                lines.append(part)
            }
        }
        if cardioSegmentCount > 0 {
            lines.append("")
            lines.append(
                "Cardio: \(CardioMetricsCalculator.formatDuration(seconds: totalCardioDurationSeconds)) · \(CardioMetricsCalculator.formatDistance(meters: totalCardioDistanceMeters))"
            )
        }
        lines.append("")
        lines.append(AppBrand.storeCreditLine(campaign: AppBrand.textShareCampaign))
        lines.append(AppBrand.storeSearchLine)
        return lines.joined(separator: "\n")
    }

    /// Short caption passed with the share image. Cardio-only sessions skip a "0 sets" line.
    /// Readiness is appended only when `includeReadiness` is true and the score is valid.
    func shareCaption(displayUnit: WeightDisplayUnit, includeReadiness: Bool = false) -> String {
        var detail = captionDetail(displayUnit: displayUnit)
        if let phrase = readinessSharePhrase(includeReadiness: includeReadiness) {
            detail += " · \(phrase)"
        }
        return "\(workoutName) done: \(detail)\n\(AppBrand.storeCreditLine(campaign: AppBrand.imageShareCampaign))"
    }

    func readinessSharePhrase(includeReadiness: Bool) -> String? {
        guard let score = ShareCardReadiness.displayedScore(optIn: includeReadiness, score: readinessScore) else {
            return nil
        }
        return "Readiness \(score)"
    }

    /// Workout name, time, and load (or cardio) for the PR card's secondary row.
    func shareSecondaryLine(displayUnit: WeightDisplayUnit) -> String {
        "\(workoutName) · \(secondaryStatDetail(displayUnit: displayUnit))"
    }

    var automaticShareVariant: ShareCardVariant {
        ShareCardVariant.automatic(personalRecordCount: personalRecordCount)
    }

    var shareMilestone: ShareCardMilestone? {
        ShareCardMilestone.detect(dayStreak: dayStreak, weekStreak: weekStreak)
    }

    var shareVariantChoices: [ShareCardVariant] {
        ShareCardVariant.choices(personalRecordCount: personalRecordCount, milestone: shareMilestone)
    }

    private func captionDetail(displayUnit: WeightDisplayUnit) -> String {
        let base: String
        if totalSets == 0, cardioSegmentCount > 0 {
            base = cardioShareDetail()
        } else {
            let volume = WorkoutShareFormatting.volume(storedPounds: totalVolumePounds, unit: displayUnit)
            base = "\(totalSets) sets · \(volume)"
        }
        guard let prs = WorkoutShareFormatting.prPhrase(personalRecordCount) else { return base }
        return "\(base) · \(prs)"
    }

    private func secondaryStatDetail(displayUnit: WeightDisplayUnit) -> String {
        if totalSets == 0, cardioSegmentCount > 0 {
            return cardioShareDetail()
        }
        var parts = [
            durationFormatted,
            WorkoutShareFormatting.volume(storedPounds: totalVolumePounds, unit: displayUnit)
        ]
        if cardioSegmentCount > 0 {
            parts.append(CardioMetricsCalculator.formatDuration(seconds: totalCardioDurationSeconds))
        }
        return parts.joined(separator: " · ")
    }

    private func cardioShareDetail() -> String {
        var parts = [CardioMetricsCalculator.formatDuration(seconds: totalCardioDurationSeconds)]
        if totalCardioDistanceMeters > 0 {
            parts.append(CardioMetricsCalculator.formatDistance(meters: totalCardioDistanceMeters))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Build summary

extension DataManager {
    /// Count PR-worthy events for sets in this session vs all prior history (completed sessions only).
    func countNewPersonalRecords(in session: WorkoutSession) -> Int {
        let priorSessions = completedSessions.filter { $0.id != session.id }
        var count = 0
        for log in session.exerciseLogs {
            guard let exId = log.workoutExercise.exerciseId else { continue }
            let name = displayName(for: log.workoutExercise)
            let priorFromHistory: [LoggedSet] = priorSessions
                .flatMap(\.exerciseLogs)
                .filter { $0.workoutExercise.exerciseId == exId }
                .flatMap(\.loggedSets)
            var priorAccumulated: [LoggedSet] = priorFromHistory
            let sortedSets = log.loggedSets.sorted { $0.timestamp < $1.timestamp }
            for set in sortedSets {
                let events = PersonalRecordDetector.detect(
                    newSet: set,
                    priorSets: priorAccumulated,
                    exerciseId: exId,
                    exerciseName: name,
                    timestamp: set.timestamp
                )
                if !events.isEmpty { count += 1 }
                priorAccumulated.append(set)
            }
        }
        return count
    }

    private func priorSetsFromHistory(exerciseId: UUID, excludingSessionId: UUID) -> [LoggedSet] {
        completedSessions
            .filter { $0.id != excludingSessionId }
            .flatMap(\.exerciseLogs)
            .filter { $0.workoutExercise.exerciseId == exerciseId }
            .flatMap(\.loggedSets)
    }

    /// Per-exercise stats and PR highlights for the completion card (session not yet in `completedSessions`).
    func buildWorkoutCompletionBreakdown(session: WorkoutSession) -> (
        lines: [WorkoutCompletionExerciseLine],
        highlights: [String],
        prHero: ShareCardPRHero?
    ) {
        var lines: [WorkoutCompletionExerciseLine] = []
        var highlights: [String] = []
        var prHero: ShareCardPRHero?
        var seenHighlightKeys = Set<String>()

        for log in session.exerciseLogs {
            guard !log.workoutExercise.isSlotPlaceholder, !log.loggedSets.isEmpty else { continue }

            let name = displayName(for: log.workoutExercise)
            let workingSets = log.loggedSets.filter { $0.countsTowardVolumeTotals }
            let cardioSets = log.loggedSets.filter { $0.countsTowardCardioTotals }
            let volumeLb = workingSets.reduce(0.0) { $0 + max(0, $1.totalVolumeLoad) }
            let topSet = WorkoutSummaryStoryTopSet.capture(from: log.loggedSets)

            if !cardioSets.isEmpty {
                let duration = cardioSets.compactMap(\.cardioMetrics?.durationSec).reduce(0, +)
                let distance = cardioSets.compactMap(\.cardioMetrics?.distanceM).reduce(0, +)
                var summaryParts: [String] = []
                if duration > 0 {
                    summaryParts.append(CardioMetricsCalculator.formatDuration(seconds: duration))
                }
                if distance > 0 {
                    summaryParts.append(CardioMetricsCalculator.formatDistance(meters: distance))
                }
                if !workingSets.isEmpty {
                    summaryParts.append("\(workingSets.count) strength sets")
                }

                var prSetCount = 0
                if let exId = log.workoutExercise.exerciseId {
                    var priorAccumulated = priorSetsFromHistory(exerciseId: exId, excludingSessionId: session.id)
                    let sortedSets = log.loggedSets.sorted { $0.timestamp < $1.timestamp }
                    for set in sortedSets {
                        let events = PersonalRecordDetector.detect(
                            newSet: set,
                            priorSets: priorAccumulated,
                            exerciseId: exId,
                            exerciseName: name,
                            timestamp: set.timestamp
                        )
                        if !events.isEmpty { prSetCount += 1 }
                        for ev in events {
                            let key = "\(ev.exerciseId.uuidString)|\(ev.kind.rawValue)"
                            if seenHighlightKeys.insert(key).inserted {
                                highlights.append("\(ev.exerciseName) — \(ev.title)")
                            }
                        }
                        prHero = capturedPRHero(existing: prHero, exerciseName: name, set: set, events: events)
                        priorAccumulated.append(set)
                    }
                }

                if workingSets.isEmpty {
                    lines.append(
                        WorkoutCompletionExerciseLine(
                            exerciseName: name,
                            workingSetCount: cardioSets.count,
                            volumePounds: 0,
                            newPRSetCount: prSetCount,
                            cardioSummary: summaryParts.isEmpty ? "\(cardioSets.count) segments" : summaryParts.joined(separator: " · "),
                            completedSetCount: cardioSets.count
                        )
                    )
                    continue
                }

                lines.append(
                    WorkoutCompletionExerciseLine(
                        exerciseName: name,
                        workingSetCount: workingSets.count + cardioSets.count,
                        volumePounds: volumeLb,
                        newPRSetCount: prSetCount,
                        cardioSummary: summaryParts.isEmpty ? nil : summaryParts.joined(separator: " · "),
                        completedSetCount: workingSets.count + cardioSets.count,
                        topSetWeightPounds: topSet.weightPounds,
                        topSetReps: topSet.reps,
                        topSetDurationSeconds: topSet.durationSeconds
                    )
                )
                continue
            }

            guard let exId = log.workoutExercise.exerciseId else {
                lines.append(
                    WorkoutCompletionExerciseLine(
                        exerciseName: name,
                        workingSetCount: workingSets.count,
                        volumePounds: volumeLb,
                        newPRSetCount: 0,
                        completedSetCount: topSet.completedSetCount,
                        topSetWeightPounds: topSet.weightPounds,
                        topSetReps: topSet.reps,
                        topSetDurationSeconds: topSet.durationSeconds
                    )
                )
                continue
            }

            var priorAccumulated = priorSetsFromHistory(exerciseId: exId, excludingSessionId: session.id)
            let sortedSets = log.loggedSets.sorted { $0.timestamp < $1.timestamp }
            var prSetCount = 0

            for set in sortedSets {
                let events = PersonalRecordDetector.detect(
                    newSet: set,
                    priorSets: priorAccumulated,
                    exerciseId: exId,
                    exerciseName: name,
                    timestamp: set.timestamp
                )
                if !events.isEmpty { prSetCount += 1 }
                for ev in events {
                    let key = "\(ev.exerciseId.uuidString)|\(ev.kind.rawValue)"
                    if seenHighlightKeys.insert(key).inserted {
                        highlights.append("\(ev.exerciseName) — \(ev.title)")
                    }
                }
                prHero = capturedPRHero(existing: prHero, exerciseName: name, set: set, events: events)
                priorAccumulated.append(set)
            }

            lines.append(
                WorkoutCompletionExerciseLine(
                    exerciseName: name,
                    workingSetCount: workingSets.count,
                    volumePounds: volumeLb,
                    newPRSetCount: prSetCount,
                    completedSetCount: topSet.completedSetCount,
                    topSetWeightPounds: topSet.weightPounds,
                    topSetReps: topSet.reps,
                    topSetDurationSeconds: topSet.durationSeconds
                )
            )
        }

        return (lines, Array(highlights.prefix(12)), prHero)
    }

    private func capturedPRHero(
        existing: ShareCardPRHero?,
        exerciseName: String,
        set: LoggedSet,
        events: [PersonalRecordEvent]
    ) -> ShareCardPRHero? {
        guard existing == nil, let first = events.first else { return existing }
        if set.countsTowardVolumeTotals, set.reps > 0, set.weight > 0 {
            return ShareCardPRHero(
                exerciseName: exerciseName,
                weightPounds: set.weight,
                reps: set.reps,
                fallbackDetail: "\(exerciseName) — \(first.title)"
            )
        }
        return ShareCardPRHero(
            exerciseName: exerciseName,
            weightPounds: nil,
            reps: nil,
            fallbackDetail: "\(first.exerciseName) — \(first.title)"
        )
    }

    func buildWorkoutCompletionSummary(
        session: WorkoutSession,
        activeElapsedSeconds: Int? = nil,
        dayStreak: Int = 0,
        weekStreak: Int = 0
    ) -> WorkoutCompletionSummary {
        let end = session.endTime ?? Date()
        let wallDuration = max(0, Int(end.timeIntervalSince(session.startTime)))
        let durationSeconds = max(0, activeElapsedSeconds ?? wallDuration)

        let resolvedLogs = session.exerciseLogs.filter { !$0.workoutExercise.isSlotPlaceholder }
        let totalResolved = resolvedLogs.count
        let withSets = resolvedLogs.filter { !$0.loggedSets.isEmpty }.count

        let workingSetsAll = session.exerciseLogs.flatMap(\.loggedSets).filter { $0.countsTowardVolumeTotals }
        let cardioSetsAll = session.exerciseLogs.flatMap(\.loggedSets).filter { $0.countsTowardCardioTotals }
        let totalSets = workingSetsAll.count
        let volume = workingSetsAll.reduce(0.0) { $0 + max(0, $1.totalVolumeLoad) }
        let cardioDuration = cardioSetsAll.compactMap(\.cardioMetrics?.durationSec).reduce(0, +)
        let cardioDistance = cardioSetsAll.compactMap(\.cardioMetrics?.distanceM).reduce(0, +)

        let prCount = countNewPersonalRecords(in: session)
        let breakdown = buildWorkoutCompletionBreakdown(session: session)
        let dayKey = TrainingProgramState.dayKey(for: end)
        // Home recomputes and saves today's readiness when the dashboard appears.
        // A UI-test score stays the completion value so the share-card toggle is deterministic.
        let readiness: Int?
        if let seeded = FitLogUITestLaunch.readinessScore {
            readiness = seeded
        } else {
            readiness = ShareCardReadiness.normalized(readinessStore.load(dayKey: dayKey)?.score)
        }

        return WorkoutCompletionSummary(
            id: session.id,
            workoutName: session.workout.name,
            durationSeconds: durationSeconds,
            totalSets: totalSets,
            totalVolumePounds: volume,
            exercisesWithSets: withSets,
            totalResolvedExercises: totalResolved,
            personalRecordCount: prCount,
            exerciseBreakdown: breakdown.lines,
            personalRecordHighlights: breakdown.highlights,
            totalCardioDurationSeconds: cardioDuration,
            totalCardioDistanceMeters: cardioDistance,
            cardioSegmentCount: cardioSetsAll.count,
            completedAt: session.endTime,
            dayStreak: dayStreak,
            weekStreak: weekStreak,
            readinessScore: readiness,
            prHero: breakdown.prHero
        )
    }
}

// MARK: - UI

struct WorkoutCompletionSummaryView: View {
    let summary: WorkoutCompletionSummary
    var hero: SessionWinHeroPresentation? = nil
    var onDone: () -> Void
    /// When set, shows a “View in History” action that opens this session in History.
    var onViewInHistory: (() -> Void)? = nil
    /// Opens Coach with a contextual prompt about this session.
    var onAskCoach: (() -> Void)? = nil
    /// Asks for the in-app review once sharing is not on screen.
    /// Returns true when StoreKit (or the UI-test probe) actually requested a review.
    var onConsiderReview: (() -> Bool)? = nil
    @EnvironmentObject var userPreferences: UserPreferences
    @State private var appearHapticTick = 0
    @State private var reviewGate = CompletionShareReviewGate()
    @State private var reviewProbeReason: String?
    #if canImport(UIKit)
    @State private var shareRoute: CompletionShareRoute?
    @State private var textShareItems: [Any] = []
    #endif

    private var resolvedHero: SessionWinHeroPresentation {
        hero ?? SessionWinHeroPresentation.fallback(from: summary)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let reviewProbeReason, FitLogUITestLaunch.shouldSurfaceReviewPrompt {
                        Label("In-app review prompt", systemImage: "star.fill")
                            .accessibilityElement(children: .ignore)
                            .accessibilityIdentifier(FitLogA11yID.reviewPrompt)
                            .accessibilityLabel("In-app review prompt \(reviewProbeReason)")
                            .accessibilityValue(reviewProbeReason)
                    }

                    SessionWinHeroView(
                        presentation: resolvedHero,
                        displayUnit: userPreferences.weightDisplayUnit,
                        onShare: {
                            #if canImport(UIKit)
                            beginSummaryShare()
                            #endif
                        }
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Text("SESSION DETAILS")
                            .font(.caption.weight(.semibold))
                            .tracking(1.1)
                            .foregroundStyle(FitlogPalette.secondaryText)
                        preservedSummaryDetails
                    }

                    if summary.cardioSegmentCount > 0 {
                        cardioSection
                    }

                    if let onViewInHistory {
                        Button {
                            onViewInHistory()
                        } label: {
                            Label("View in History", systemImage: "chart.bar.doc.horizontal")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityLabel("View in History")
                        .accessibilityHint(
                            WorkoutCompletionNavigation.viewInHistoryAccessibilityHint(
                                workoutName: summary.workoutName
                            )
                        )
                    }

                    if let onAskCoach {
                        Rectangle()
                            .fill(FitlogPalette.cardBorder)
                            .frame(height: 1)
                        Button(action: onAskCoach) {
                            HStack {
                                Text("Ask Coach")
                                    .font(.body)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                Spacer()
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .foregroundStyle(FitlogPalette.accent)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ask Coach")
                        .accessibilityHint("Opens Coach with a prompt about this workout")
                        .accessibilityIdentifier(FitLogA11yID.completionAskCoach)
                        .accessibilityAddTraits(.isButton)
                    }

                    if !summary.personalRecordHighlights.isEmpty {
                        prHighlightsSection
                    }

                    if !summary.exerciseBreakdown.isEmpty {
                        exerciseBreakdownSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .carbideScreen()
            .navigationTitle("Workout complete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack {
                        #if canImport(UIKit)
                        Button {
                            beginTextShare()
                        } label: {
                            Label("Text", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Text")
                        .accessibilityHint("Shares a text summary of this workout")
                        Button {
                            beginImageShare()
                        } label: {
                            Label("Image", systemImage: "photo")
                        }
                        .accessibilityIdentifier(FitLogA11yID.completionImageShare)
                        .accessibilityLabel("Image")
                        .accessibilityHint("Opens a preview to share a workout card")
                        #else
                        ShareLink(item: summary.shareLines(displayUnit: userPreferences.weightDisplayUnit)) {
                            Label("Text", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Text")
                        .accessibilityHint("Shares a text summary of this workout")
                        #endif
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onDone)
                        .fontWeight(.semibold)
                        .accessibilityHint("Dismisses the workout summary")
                        .carbideToolbarTextButton()
                }
            }
            .sensoryFeedback(.success, trigger: appearHapticTick)
            .onAppear {
                appearHapticTick += 1
                AccessibilityNotification.Announcement(
                    WorkoutCompletionAnnouncement.message(
                        summary: summary,
                        hero: resolvedHero,
                        displayUnit: userPreferences.weightDisplayUnit
                    )
                ).post()
            }
            .task {
                // `.task` cancels if this view goes away. Text and image share set
                // `shareVisible` before their sheets appear, so this resume does not
                // ask for a review while either sheet is up.
                // The UI-test probe uses a longer settle so a slow simulator can open
                // the share preview before this timer. Production stays at one second.
                let settle = FitLogUITestLaunch.shouldSurfaceReviewPrompt
                    ? UInt64(30_000_000_000)
                    : CompletionShareReviewGate.settleBeforeReviewNanoseconds
                try? await Task.sleep(nanoseconds: settle)
                guard !Task.isCancelled else { return }
                deliverReview(reviewGate.completionSettled())
            }
            .onAppear {
                showStoredReviewProbeIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: .fitlogUITestReviewPrompted)) { note in
                reviewProbeReason = note.userInfo?[FitLogUITestLaunch.reviewProbeReasonKey] as? String
                    ?? FitLogUITestReviewProbe.lastReason
            }
            .onDisappear {
                if reviewGate.shareVisible {
                    // The share sheet's dismiss path asks for the review. Drop a stuck hold
                    // if this completion surface is going away underneath it.
                    AppStoreReviewPrompting.live.cancelShareHold()
                    return
                }
                deliverReview(reviewGate.completionDismissed())
            }
            #if canImport(UIKit)
            .sheet(item: $shareRoute, onDismiss: handleShareDismiss) { route in
                switch route {
                case .text:
                    ActivityShareSheet(
                        items: textShareItems,
                        variant: summary.automaticShareVariant,
                        format: nil,
                        channel: .text
                    )
                        .ignoresSafeArea()
                case .imagePreview:
                    WorkoutSharePreviewSheet(
                        summary: summary,
                        displayUnit: userPreferences.weightDisplayUnit
                    )
                case .summaryStory:
                    WorkoutSummaryStoryPreviewSheet(
                        summary: summary,
                        displayUnit: userPreferences.weightDisplayUnit
                    )
                }
            }
            #endif
        }
    }

    private var preservedSummaryDetails: some View {
        VStack(alignment: .leading, spacing: 10) {
            detailRow("Workout", value: summary.workoutName)
            detailRow("Duration", value: summary.durationFormatted)
            detailRow("Working sets", value: "\(summary.totalSets)")
            let vol = WeightStoreConversion.displayValue(
                storedPounds: summary.totalVolumePounds,
                unit: userPreferences.weightDisplayUnit
            )
            detailRow(
                "Volume",
                value: "\(String(format: "%.0f", vol)) \(userPreferences.weightDisplayUnit.shortLabel)"
            )
            detailRow(
                "Exercises logged",
                value: "\(summary.exercisesWithSets) of \(summary.totalResolvedExercises)"
            )
            if summary.personalRecordCount > 0 {
                detailRow("PR sets (this workout)", value: "\(summary.personalRecordCount)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var cardioSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CARDIO")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(FitlogPalette.secondaryText)
            CardioCompletionRingView(
                durationSeconds: summary.totalCardioDurationSeconds,
                distanceMeters: summary.totalCardioDistanceMeters,
                durationGoalSeconds: nil,
                distanceGoalMeters: nil
            )
            detailRow("Segments", value: "\(summary.cardioSegmentCount)")
        }
    }

    private var prHighlightsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PR HIGHLIGHTS")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(FitlogPalette.secondaryText)
            ForEach(Array(summary.personalRecordHighlights.enumerated()), id: \.offset) { i, line in
                Label(line, systemImage: "trophy.fill")
                    .id(i)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.caution)
                    .symbolRenderingMode(.hierarchical)
            }
        }
    }

    private var exerciseBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BY EXERCISE")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(FitlogPalette.secondaryText)
            ForEach(summary.exerciseBreakdown) { row in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.exerciseName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(FitlogPalette.primaryText)
                        if let cardio = row.cardioSummary {
                            Text(cardio)
                                .font(.caption)
                                .foregroundStyle(FitlogPalette.chartSecondary)
                        } else {
                            Text("\(row.workingSetCount) working sets")
                                .font(.caption)
                                .foregroundStyle(FitlogPalette.secondaryText)
                        }
                    }
                    Spacer(minLength: 8)
                    if row.newPRSetCount > 0 {
                        Text("PR")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(FitlogPalette.caution.opacity(0.22)))
                    }
                    if let cardio = row.cardioSummary, row.volumePounds > 0 {
                        let v = WeightStoreConversion.displayValue(
                            storedPounds: row.volumePounds,
                            unit: userPreferences.weightDisplayUnit
                        )
                        let unit = userPreferences.weightDisplayUnit.shortLabel
                        let volStr = v == floor(v) ? "\(Int(v)) \(unit)" : String(format: "%.1f %@", v, unit)
                        Text("\(volStr) · \(cardio)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.trailing)
                    } else if row.cardioSummary != nil {
                        Text("\(row.workingSetCount) segments")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(FitlogPalette.secondaryText)
                    } else {
                        let v = WeightStoreConversion.displayValue(
                            storedPounds: row.volumePounds,
                            unit: userPreferences.weightDisplayUnit
                        )
                        let unit = userPreferences.weightDisplayUnit.shortLabel
                        Text(v == floor(v) ? "\(Int(v)) \(unit)" : String(format: "%.1f %@", v, unit))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                }
            }
        }
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func deliverReview(_ action: CompletionShareReviewGate.Action) {
        guard action == .request else { return }
        let requested = onConsiderReview?() ?? false
        if !requested {
            // Paywall collision or an ineligible moment must not burn this completion's gate.
            reviewGate.releaseUnfulfilledRequest()
        }
    }

    #if canImport(UIKit)
    private func beginTextShare() {
        holdReviewForShare()
        textShareItems = [summary.shareLines(displayUnit: userPreferences.weightDisplayUnit)]
        shareRoute = .text
    }

    private func beginImageShare() {
        holdReviewForShare()
        shareRoute = .imagePreview
    }

    private func beginSummaryShare() {
        holdReviewForShare()
        shareRoute = .summaryStory
    }

    private func holdReviewForShare() {
        reviewGate.shareBecameVisible()
        AppStoreReviewPrompting.live.setSharePresentationActive(true)
    }

    private func handleShareDismiss() {
        let flushed = AppStoreReviewPrompting.live.setSharePresentationActive(false)
        if flushed {
            reviewGate.markRequested()
        } else {
            deliverReview(reviewGate.shareDismissed())
        }
        showStoredReviewProbeIfNeeded()
    }

    private func showStoredReviewProbeIfNeeded() {
        guard FitLogUITestLaunch.shouldSurfaceReviewPrompt else { return }
        if let reason = FitLogUITestReviewProbe.lastReason {
            reviewProbeReason = reason
        }
    }
    #endif
}

#if canImport(UIKit)
private enum CompletionShareRoute: String, Identifiable {
    case text
    case imagePreview
    case summaryStory

    var id: String { rawValue }
}
#endif
