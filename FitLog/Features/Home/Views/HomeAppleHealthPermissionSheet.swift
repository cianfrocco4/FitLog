//
//  HomeAppleHealthPermissionSheet.swift
//  FitLog
//
//  Guidance when HealthKit cannot present the permission sheet again.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct HomeAppleHealthPermissionSheet: View {
    var kind: HomeAppleHealthGuidanceKind = .permissions
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                Label(title, systemImage: "heart.text.square.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(message)
                    .carbideBody()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if kind == .permissions {
                    Button {
                        openSettings()
                    } label: {
                        Text(HomeAppleHealthConnectPolicy.openSettingsTitle)
                            .carbideSectionHeader()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Opens iOS Settings so you can enable Carbide in Health")

                    Button {
                        openHealthApp()
                    } label: {
                        Text(HomeAppleHealthConnectPolicy.openHealthTitle)
                            .carbideSectionHeader()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityHint("Opens the Apple Health app")
                }

                Spacer(minLength: 0)
            }
            .padding(CarbideSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(FitlogPalette.canvas)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(HomeAppleHealthConnectPolicy.dismissTitle, action: onDismiss)
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("home.readiness.healthPermissionGuidance")
    }

    private var title: String {
        switch kind {
        case .permissions:
            return HomeAppleHealthConnectPolicy.guidanceTitle
        case .unavailable:
            return HomeAppleHealthConnectPolicy.unavailableTitle
        }
    }

    private var message: String {
        switch kind {
        case .permissions:
            return HomeAppleHealthConnectPolicy.guidanceMessage
        case .unavailable:
            return HomeAppleHealthConnectPolicy.unavailableMessage
        }
    }

    private func openSettings() {
#if canImport(UIKit)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
#endif
    }

    private func openHealthApp() {
#if canImport(UIKit)
        guard let url = URL(string: "x-apple-health://") else { return }
        UIApplication.shared.open(url)
#endif
    }
}

#if DEBUG
#Preview("Health permission guidance") {
    HomeAppleHealthPermissionSheet(onDismiss: {})
        .preferredColorScheme(.dark)
}
#endif
