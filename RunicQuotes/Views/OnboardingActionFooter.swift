//
//  OnboardingActionFooter.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

/// Footer actions for the onboarding flow.
struct OnboardingActionFooter: View {
    let currentPage: OnboardingView.Page
    let palette: AppThemePalette
    let requestNotifications: () -> Void
    let moveForward: () -> Void
    let savePreferencesAndFinish: () -> Void

    var body: some View {
        LiquidActionCluster(palette: self.palette) {
            switch self.currentPage {
            case .splash:
                EmptyView()
            case .intro, .atmosphere:
                self.primaryButton("Continue", systemImage: "arrow.right") {
                    Haptics.trigger(.newQuote)
                    self.moveForward()
                }
                .accessibilityIdentifier(self.currentPage == .intro ? "onboarding_intro_continue" : "onboarding_script_continue")
            case .notifications:
                VStack(spacing: DesignTokens.Spacing.sm) {
                    self.primaryButton("Enable Notifications", systemImage: "bell") {
                        Haptics.trigger(.newQuote)
                        self.requestNotifications()
                    }

                    Button("Not Now") {
                        Haptics.trigger(.newQuote)
                        self.moveForward()
                    }
                    .frame(minHeight: 44)
                    .buttonStyle(LiquidProminentButtonStyle(palette: self.palette, emphasized: false))
                    .accessibilityIdentifier("onboarding_skip_reminder")
                }
            case .ready:
                self.primaryButton("Enter the Runes", systemImage: "sparkles") {
                    Haptics.trigger(.newQuote)
                    self.savePreferencesAndFinish()
                }
                .accessibilityIdentifier("onboarding_finish")
            }
        }
        .frame(maxWidth: 420)
    }

    private func primaryButton(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void,
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(LiquidProminentButtonStyle(palette: self.palette, emphasized: true))
    }
}
