//
//  CoachPlanPreviewView.swift
//  FitLog
//
//  Robinhood-style Guided Coach plan summary: hairline rows, one CTA, collapsed details.
//

import SwiftUI

struct CoachPlanPreviewView: View {
    let blueprint: CoachBlueprint
    @Binding var scheduleSessions: Int
    @Binding var weekdays: Set<Int>
    @Binding var finalNotes: String
    let autoUpdates: [CoachRecommendationChange]
    let isLoading: Bool
    let requiresPremium: Bool
    let onUpdateRecommendation: (CoachRecommendationTopic, String) -> Void
    let onUpdateSchedule: (Int, Set<Int>) -> Void
    let onDiscuss: (CoachRecommendationTopic) -> Void
    let onBuild: () -> Void

    @State private var programNameDraft: String = ""
    @State private var showCustomizeDetails = false
    @State private var expandedWhy: Set<CoachRecommendationTopic> = []
    @State private var activeSheet: PlanPreviewSheet?
    @State private var pendingDiscussTopic: CoachRecommendationTopic?
    @FocusState private var isFinalNotesFocused: Bool
    @FocusState private var isProgramNameFocused: Bool

    private enum PlanPreviewSheet: Identifiable {
        case schedule
        case picker(CoachRecommendationTopic)
        case discuss

        var id: String {
            switch self {
            case .schedule: return "schedule"
            case .picker(let topic): return "picker-\(topic.rawValue)"
            case .discuss: return "discuss"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                summaryCard
                customizeDetails
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDismissToolbar()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            buildBar
        }
        .carbideScreen()
        .sheet(item: $activeSheet, onDismiss: {
            if let topic = pendingDiscussTopic {
                pendingDiscussTopic = nil
                onDiscuss(topic)
            }
        }) { sheet in
            sheetContent(for: sheet)
        }
        .onAppear {
            programNameDraft = blueprint.programName
            scheduleSessions = blueprint.sessionsPerWeek
            weekdays = Set(blueprint.preferredWeekdays)
        }
        .onChange(of: blueprint.programName) { _, newValue in
            if programNameDraft != newValue {
                programNameDraft = newValue
            }
        }
    }

    // MARK: - Header + summary

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(CoachPlanPreviewPresentation.screenTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(blueprint.programName)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summaryCard: some View {
        VStack(spacing: 0) {
            Button {
                activeSheet = .schedule
            } label: {
                ProgramHairlineRow(
                    title: CoachPlanPreviewPresentation.scheduleTitle,
                    value: CoachPlanPreviewPresentation.scheduleSummary(
                        sessions: scheduleSessions,
                        weekdays: weekdays
                    )
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(CoachPlanPreviewPresentation.scheduleTitle), \(CoachPlanPreviewPresentation.scheduleSummary(sessions: scheduleSessions, weekdays: weekdays))")
            .accessibilityHint("Opens schedule options")
            .accessibilityAddTraits(.isButton)

            ForEach(CoachPlanPreviewPresentation.primaryTopics, id: \.self) { topic in
                ProgramHairlineDivider()
                summaryButton(for: topic)
            }
        }
    }

    private func summaryButton(for topic: CoachRecommendationTopic) -> some View {
        let current = CoachPlanPreviewPresentation.currentValue(for: topic, blueprint: blueprint)
        return Button {
            activeSheet = .picker(topic)
        } label: {
            ProgramHairlineRow(title: topic.title, value: current)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(topic.title), \(current)")
        .accessibilityHint("Opens \(topic.title.lowercased()) options")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Customize details

    private var customizeDetails: some View {
        DisclosureGroup(isExpanded: $showCustomizeDetails) {
            VStack(alignment: .leading, spacing: 0) {
                nameEditor
                ProgramHairlineDivider()
                trainingStyleSection
                explanationsSection
                ProgramHairlineDivider()
                discussRow
                updatesAndNotes
                timelineSection
                finalNotesEditor
            }
            .padding(.top, 8)
        } label: {
            Text(CoachPlanPreviewPresentation.customizeTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
        }
        .accessibilityHint("Show program name, training style, explanations, coach discussion, timeline, and notes")
    }

    private var nameEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachPlanPreviewPresentation.programNameTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
            TextField("Program name", text: $programNameDraft)
                .textFieldStyle(.roundedBorder)
                .focused($isProgramNameFocused)
                .accessibilityLabel("Program name")
                .accessibilityHint("Edit the name of your program")
                .onSubmit { commitName() }
                .onChange(of: programNameDraft) { _, newValue in
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        let fallback = blueprint.recommendation(for: .programName)?.recommendedValue ?? blueprint.programName
                        onUpdateRecommendation(.programName, fallback)
                    } else if trimmed != blueprint.programName {
                        onUpdateRecommendation(.programName, trimmed)
                    }
                }
        }
        .padding(.vertical, 12)
    }

    private var trainingStyleSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CoachPlanPreviewPresentation.trainingStyleTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(CoachPlanPreviewPresentation.trainingStyleTopics.enumerated()), id: \.element) { index, topic in
                if index > 0 { ProgramHairlineDivider() }
                summaryButton(for: topic)
            }
        }
    }

    @ViewBuilder
    private var explanationsSection: some View {
        let topics = CoachPlanPreviewPresentation.primaryTopics + CoachPlanPreviewPresentation.trainingStyleTopics
        let explained = topics.filter { !CoachPlanPreviewPresentation.rationale(for: $0, blueprint: blueprint).isEmpty }
        if !explained.isEmpty {
            ProgramHairlineDivider()
            VStack(alignment: .leading, spacing: 12) {
                Text("Why this plan")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(explained, id: \.self) { topic in
                    whySection(for: topic)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var discussRow: some View {
        Button {
            activeSheet = .discuss
        } label: {
            ProgramHairlineRow(
                title: CoachPlanPreviewPresentation.discussTitle,
                value: nil,
                subtitle: "Ask about any part of this plan"
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CoachPlanPreviewPresentation.discussTitle)
        .accessibilityHint("Choose a topic to discuss with the coach")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var updatesAndNotes: some View {
        if !autoUpdates.isEmpty || !blueprint.changes.isEmpty || !dedupedWarnings.isEmpty {
            ProgramHairlineDivider()
            VStack(alignment: .leading, spacing: 10) {
                if !autoUpdates.isEmpty {
                    Text("Updated for your schedule")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                    ForEach(autoUpdates) { change in
                        Text("\(change.topic.title) → \(change.afterValue)")
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                if !blueprint.changes.isEmpty {
                    Text("Changes you made")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                    ForEach(blueprint.changes) { change in
                        Text(change.diffDescription)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                if !dedupedWarnings.isEmpty {
                    Text(CoachPlanPreviewPresentation.notesTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                    ForEach(dedupedWarnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.caution)
                    }
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgramHairlineDivider()
            Text(CoachPlanPreviewPresentation.timelineTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)
            ForEach(blueprint.blockSpecs.indices, id: \.self) { index in
                let block = blueprint.blockSpecs[index]
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(block.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer(minLength: 8)
                        Text("\(block.durationWeeks) wk")
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                    Text(block.focus.displayTitle)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                    Text(phaseAimLine(for: block))
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "\(block.title), \(block.durationWeeks) weeks. What you'll aim for: \(phaseAimLine(for: block))"
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Program timeline")
    }

    private var finalNotesEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgramHairlineDivider()
            Text(CoachPlanPreviewPresentation.finalNotesTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 12)
            TextField("Anything else before we build?", text: $finalNotes, axis: .vertical)
                .lineLimit(2 ... 4)
                .textFieldStyle(.roundedBorder)
                .focused($isFinalNotesFocused)
                .accessibilityLabel("Final notes")
                .accessibilityHint("Optional notes before building. Tap Done to dismiss the keyboard.")
        }
        .padding(.bottom, 8)
    }

    // MARK: - CTA

    private var buildBar: some View {
        VStack(spacing: 0) {
            ProgramHairlineDivider()
            Button {
                isFinalNotesFocused = false
                isProgramNameFocused = false
                fitlogDismissKeyboard()
                onBuild()
            } label: {
                Group {
                    if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                                .tint(FitlogPalette.obsidian)
                            Text(CoachPlanPreviewPresentation.buildingTitle)
                        }
                    } else {
                        VStack(spacing: 2) {
                            Text(CoachPlanPreviewPresentation.buildTitle)
                            if requiresPremium {
                                Text("Premium")
                                    .font(.caption2.weight(.semibold))
                                    .opacity(0.9)
                            }
                        }
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.carbideProminent)
            .disabled(isLoading)
            .accessibilityLabel(isLoading ? "Building your program" : "Build my program")
            .accessibilityHint(
                requiresPremium
                    ? "Requires Premium to generate with AI"
                    : "Generate your training program from this plan"
            )
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(FitlogPalette.canvas)
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetContent(for sheet: PlanPreviewSheet) -> some View {
        switch sheet {
        case .schedule:
            scheduleSheet
        case .picker(let topic):
            optionPickerSheet(for: topic)
        case .discuss:
            discussTopicSheet
        }
    }

    private var scheduleSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Stepper(
                        value: Binding(
                            get: { CoachScheduleSync.clampSessions(scheduleSessions, to: weekdays) },
                            set: { newValue in
                                let clamped = CoachScheduleSync.clampSessions(newValue, to: weekdays)
                                scheduleSessions = clamped
                                onUpdateSchedule(clamped, weekdays)
                            }
                        ),
                        in: 1 ... CoachScheduleSync.maxSessions(for: weekdays)
                    ) {
                        Text("Sessions per week: \(CoachScheduleSync.clampSessions(scheduleSessions, to: weekdays))")
                    }
                    .accessibilityLabel("Sessions per week")

                    Text("Preferred days (optional)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                        ForEach(CoachScheduleSync.orderedWeekdayNumbers(), id: \.self) { day in
                            let selected = weekdays.contains(day)
                            let symbol = CoachScheduleSync.shortSymbol(for: day)
                            Button {
                                let result = CoachScheduleSync.toggleWeekday(day, sessions: scheduleSessions, weekdays: weekdays)
                                weekdays = result.weekdays
                                scheduleSessions = result.sessions
                                onUpdateSchedule(result.sessions, result.weekdays)
                            } label: {
                                Text(String(symbol.prefix(1)))
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? Color.accentColor.opacity(0.2) : Color(.secondarySystemGroupedBackground))
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(symbol), \(selected ? "selected" : "not selected")")
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(CoachPlanPreviewPresentation.scheduleTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { activeSheet = nil }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func optionPickerSheet(for topic: CoachRecommendationTopic) -> some View {
        let current = CoachPlanPreviewPresentation.currentValue(for: topic, blueprint: blueprint)
        let options = CoachPlanPreviewPresentation.options(for: topic, current: current)
        return NavigationStack {
            List {
                ForEach(options, id: \.self) { option in
                    Button {
                        onUpdateRecommendation(topic, option)
                        activeSheet = nil
                    } label: {
                        HStack {
                            Text(option)
                                .foregroundStyle(FitlogPalette.primaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if option == current {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(FitlogPalette.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityLabel(option)
                    .accessibilityAddTraits(option == current ? [.isButton, .isSelected] : .isButton)
                    .accessibilityHint("Select \(option)")
                }
            }
            .navigationTitle(topic.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { activeSheet = nil }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var discussTopicSheet: some View {
        NavigationStack {
            List {
                ForEach(CoachPlanPreviewPresentation.discussTopics, id: \.self) { topic in
                    Button {
                        pendingDiscussTopic = topic
                        activeSheet = nil
                    } label: {
                        ProgramHairlineRow(
                            title: topic.title,
                            value: CoachPlanPreviewPresentation.currentValue(for: topic, blueprint: blueprint)
                        )
                    }
                    .accessibilityLabel("Discuss \(topic.title)")
                    .accessibilityHint("Ask the coach about \(topic.title.lowercased())")
                }
            }
            .navigationTitle(CoachPlanPreviewPresentation.discussTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { activeSheet = nil }
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Why / helpers

    @ViewBuilder
    private func whySection(for topic: CoachRecommendationTopic) -> some View {
        let rationale = CoachPlanPreviewPresentation.rationale(for: topic, blueprint: blueprint)
        if !rationale.isEmpty {
            let isLong = rationale.count > 120 || rationale.contains("\n")
            let isExpanded = expandedWhy.contains(topic)

            VStack(alignment: .leading, spacing: 4) {
                Text(topic.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(rationale)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(isLong && !isExpanded ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Why this: \(rationale)")

                if isLong {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if isExpanded {
                                expandedWhy.remove(topic)
                            } else {
                                expandedWhy.insert(topic)
                            }
                        }
                    } label: {
                        Text(isExpanded ? "Show less" : "Show more")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityHint(isExpanded ? "Collapse coach rationale" : "Expand full coach rationale for \(topic.title)")
                }
            }
        }
    }

    private var dedupedWarnings: [String] {
        CoachRecommendationEngine.dedupeWarnings(blueprint.warnings)
    }

    private func phaseAimLine(for block: DynamicBlockGenerationSpec) -> String {
        let primary = CoachGoalProgramming.resolve(
            from: blueprint.primaryGoal,
            experienceLevel: blueprint.experienceLevel
        ).goal
        return ProgramPhaseGoalFactory.previewLine(
            focus: block.focus,
            durationWeeks: block.durationWeeks,
            sessionsPerWeek: scheduleSessions,
            primaryGoal: primary,
            isDeload: block.isDeloadBlock || block.focus.kind == .deload
        )
    }

    private func commitName() {
        let trimmed = programNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onUpdateRecommendation(.programName, trimmed)
    }
}

#Preview("Light") {
    CoachPlanPreviewView(
        blueprint: CoachRecommendationEngine.buildBlueprint(from: CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            sessionDurationMinutes: 60
        )),
        scheduleSessions: .constant(4),
        weekdays: .constant([2, 4, 5, 6]),
        finalNotes: .constant(""),
        autoUpdates: [],
        isLoading: false,
        requiresPremium: true,
        onUpdateRecommendation: { _, _ in },
        onUpdateSchedule: { _, _ in },
        onDiscuss: { _ in },
        onBuild: {}
    )
}

#Preview("Dark XXL") {
    CoachPlanPreviewView(
        blueprint: {
            var bp = CoachRecommendationEngine.buildBlueprint(from: CoachIntakeSnapshot(
                primaryGoal: CoachGoalPick.fatLoss.rawValue,
                experienceLevel: CoachExperiencePick.beginner.rawValue,
                sessionsPerWeek: 5,
                limitationsNotes: "Knee discomfort"
            ))
            _ = CoachRecommendationEngine.applyRecommendationChange(
                to: &bp,
                topic: .programName,
                newValue: "Cut Season"
            )
            return bp
        }(),
        scheduleSessions: .constant(5),
        weekdays: .constant([]),
        finalNotes: .constant("Prefer morning sessions"),
        autoUpdates: [],
        isLoading: false,
        requiresPremium: true,
        onUpdateRecommendation: { _, _ in },
        onUpdateSchedule: { _, _ in },
        onDiscuss: { _ in },
        onBuild: {}
    )
    .environment(\.sizeCategory, .accessibilityExtraExtraExtraLarge)
    .preferredColorScheme(.dark)
}
