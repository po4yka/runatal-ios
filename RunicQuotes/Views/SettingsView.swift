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
    @State private var showReplayAlert = false
    @State private var replayAlertMessage = ""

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
                SettingsAboutSectionView(palette: self.palette, showTipsAgain: self.replayTips)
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
            .alert("Settings error", isPresented: Binding(
                get: { self.viewModel.state.errorMessage != nil },
                set: { if !$0 { self.viewModel.dismissError() } },
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(self.viewModel.state.errorMessage ?? "")
            }
            .alert("Reading tips", isPresented: self.$showReplayAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(self.replayAlertMessage)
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

    private func replayTips() {
        do {
            try self.featureDiscoveryController.replayTips()
            self.replayAlertMessage = "Tips will appear again as you read."
        } catch {
            self.replayAlertMessage = "Could not reset tips. Try again later."
        }
        self.showReplayAlert = true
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
