//
//  RestTimerAlertSettingsView.swift
//  FitLog
//
//  Workout rest-timer alert preferences: music-friendly ducking and haptics-only.
//

import SwiftUI

struct RestTimerAlertSettingsView: View {
    @State private var model: RestTimerAlertSettingsModel

    init(defaults: UserDefaults = .standard) {
        _model = State(initialValue: RestTimerAlertSettingsModel(defaults: defaults))
    }

    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(
                    get: { model.dontInterruptAudio },
                    set: { model.setDontInterruptAudio($0) }
                )) {
                    VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                        Text(RestTimerAlertSettingsPresentation.dontInterruptAudioTitle)
                            .carbideBody()
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(RestTimerAlertSettingsPresentation.dontInterruptAudioHint)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                .tint(FitlogPalette.accent)
                .disabled(!RestTimerAlertSettingsPresentation.isDontInterruptAudioEnabled(hapticsOnly: model.hapticsOnly))
                .accessibilityLabel(RestTimerAlertSettingsPresentation.dontInterruptAudioTitle)
                .accessibilityHint(
                    model.hapticsOnly
                        ? RestTimerAlertSettingsPresentation.hapticsOnlySoundMutedCaption
                        : RestTimerAlertSettingsPresentation.dontInterruptAudioHint
                )
                .accessibilityAddTraits(.isToggle)
                .accessibilityIdentifier(FitLogA11yID.restTimerDontInterruptAudio)

                Toggle(isOn: Binding(
                    get: { model.hapticsOnly },
                    set: { model.setHapticsOnly($0) }
                )) {
                    VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                        Text(RestTimerAlertSettingsPresentation.hapticsOnlyTitle)
                            .carbideBody()
                            .foregroundStyle(FitlogPalette.primaryText)
                        Text(
                            model.hapticsOnly
                                ? RestTimerAlertSettingsPresentation.hapticsOnlySoundMutedCaption
                                : RestTimerAlertSettingsPresentation.hapticsOnlyHint
                        )
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                .tint(FitlogPalette.accent)
                .accessibilityLabel(RestTimerAlertSettingsPresentation.hapticsOnlyTitle)
                .accessibilityHint(RestTimerAlertSettingsPresentation.hapticsOnlyHint)
                .accessibilityAddTraits(.isToggle)
                .accessibilityIdentifier(FitLogA11yID.restTimerHapticsOnly)
            } header: {
                Text("Rest complete")
            } footer: {
                Text(RestTimerAlertSettingsPresentation.footerCaption(for: model.settings))
                    .font(.caption2)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityIdentifier(FitLogA11yID.restTimerAlertCaption)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(FitlogPalette.canvas)
        .navigationTitle(RestTimerAlertSettingsPresentation.screenTitle)
        .navigationBarTitleDisplayMode(.large)
        .sensoryFeedback(.selection, trigger: model.dontInterruptAudio)
        .sensoryFeedback(.selection, trigger: model.hapticsOnly)
    }
}

#Preview("Rest timer alerts") {
    NavigationStack {
        RestTimerAlertSettingsView(
            defaults: UserDefaults(suiteName: "fitlog.preview.restTimerAlerts") ?? .standard
        )
    }
}

#Preview("Rest timer alerts Dark") {
    NavigationStack {
        RestTimerAlertSettingsView(
            defaults: UserDefaults(suiteName: "fitlog.preview.restTimerAlerts.dark") ?? .standard
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Rest timer alerts Compact") {
    NavigationStack {
        RestTimerAlertSettingsView(
            defaults: UserDefaults(suiteName: "fitlog.preview.restTimerAlerts.compact") ?? .standard
        )
    }
    .environment(\.sizeCategory, .accessibilityExtraLarge)
}
