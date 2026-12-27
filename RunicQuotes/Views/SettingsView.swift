//
//  SettingsView.swift
//  RunicQuotes
//
//  Created by Claude on 07.10.25.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var dailyReminderViewModel: DailyReminderViewModel
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: SettingsViewModel
    @State private var replayAlertMessage: String?

    init(viewModel: SettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
                self.readingSettings
                Divider()
                DailyReminderView(viewModel: self.dailyReminderViewModel)
                Divider()
                SettingsWidgetSectionView(
                    viewModel: self.viewModel,
                    palette: self.palette,
                    tipRefreshID: self.featureDiscoveryController.refreshID,
                )
                Divider()
                SettingsAccessibilitySectionView(palette: self.palette)
                Divider()
                SettingsAboutSectionView(palette: self.palette, showTipsAgain: {
                    self.replayAlertMessage = Self.replayTips(using: self.featureDiscoveryController)
                })
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        .navigationTitle("Settings")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { self.dismiss() }
                        .accessibilityIdentifier("settings_done")
                }
            }
            .task { self.viewModel.onAppear() }
            .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
                self.viewModel.onAppear()
            }
            .alert("Settings error", item: Binding(
                get: { self.viewModel.state.errorMessage },
                set: { if $0 == nil { self.viewModel.dismissError() } },
            )) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
            .alert("Reading tips", item: self.$replayAlertMessage) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
    }

    @ViewBuilder
    private var readingSettings: some View {
        Text("Reading")
            .font(DesignTokens.Typography.pageTitle)
            .foregroundStyle(self.palette.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("settings_header")
        SettingsLivePreviewSectionView(viewModel: self.viewModel, palette: self.palette)
        OnboardingView(selectedScript: self.viewModel.state.selectedScript) { self.viewModel.onAppear() }
        SettingsTypographySectionView(
            viewModel: self.viewModel,
            palette: self.palette,
            tipRefreshID: self.featureDiscoveryController.refreshID,
        )
        SettingsAppearanceSectionView(viewModel: self.viewModel, palette: self.palette)
    }

    static func replayTips(using discovery: FeatureDiscoveryController) -> String {
        do {
            try discovery.replayTips()
            return "Tips will appear again as you read."
        } catch {
            return "Could not reset tips. Try again later."
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView(viewModel: SettingsViewModel(preferencesRepository: PreviewUserPreferencesRepository.shared))
    }
    .environmentObject(FeatureDiscoveryController.preview())
    .environmentObject(ReadingAppearanceController.preview())
    .environmentObject(DailyReminderViewModel.preview())
}
