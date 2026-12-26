//
//  DailyReminderView.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

struct DailyReminderView: View {
    @ObservedObject var viewModel: DailyReminderViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var showProgress = false
    @State private var refreshAfterBackground = false
    @Environment(\.runicTheme) private var runicTheme

    var body: some View {
        let palette = AppThemePalette.themed(self.runicTheme, for: self.colorScheme)
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Toggle("Daily reading reminder", isOn: Binding(
                get: { self.viewModel.state.isRequested },
                set: { value in Task { await self.viewModel.setEnabled(value) } },
            ))
            .font(DesignTokens.Typography.sectionTitle)
            .frame(minHeight: 44)
            .accessibilityIdentifier("daily_reminder_enabled")
            if self.showProgress {
                ProgressView("Updating reminder")
                    .accessibilityIdentifier("daily_reminder_progress")
            }
            if self.viewModel.state.isRequested, !self.viewModel.state.isEnabled, !self.viewModel.state.isWorking {
                Text("Reminder paused. It can resume when you allow notifications. Turn it off here to cancel it.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Get a daily reminder to open today’s passage.")
                .font(.footnote)
                .foregroundStyle(palette.textSecondary)
            if self.dynamicTypeSize.isAccessibilitySize {
                Text("Reminder time").accessibilityHidden(true)
                self.timePicker.labelsHidden()
            } else {
                self.timePicker
            }
            if let error = self.viewModel.state.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(palette.error)
                    .accessibilityIdentifier("daily_reminder_error")
                #if canImport(UIKit)
                    if error == DailyReminderError.permissionDenied.localizedDescription, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        Link("Open notification settings", destination: url)
                            .foregroundStyle(palette.accent)
                            .frame(minHeight: 44)
                    }
                #endif
            }
        }
        .foregroundStyle(palette.textPrimary)
        .tint(palette.accent)
        .disabled(self.viewModel.state.isWorking)
        .task { await self.viewModel.onAppear() }
        .task(id: self.viewModel.state.isWorking) {
            self.showProgress = false
            guard self.viewModel.state.isWorking else { return }
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self.showProgress = true }
        }
        .onChange(of: self.scenePhase) { _, phase in
            if phase == .background {
                self.refreshAfterBackground = true
            } else if phase == .active, self.refreshAfterBackground {
                self.refreshAfterBackground = false
                Task { await self.viewModel.onAppear() }
            }
        }
    }

    private var timePicker: some View {
        DatePicker("Reminder time", selection: Binding(
            get: { self.viewModel.state.time.date },
            set: { date in Task { await self.viewModel.setTime(date) } },
        ), displayedComponents: .hourAndMinute)
            .accessibilityIdentifier("daily_reminder_time")
    }
}
