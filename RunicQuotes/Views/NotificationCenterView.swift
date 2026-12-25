//
//  NotificationCenterView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

/// The Home toolbar and Settings edit the same daily reminder.
struct NotificationCenterView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @EnvironmentObject private var dailyReminderViewModel: DailyReminderViewModel

    var body: some View {
        LiquidListScaffold(palette: .themed(self.runicTheme, for: self.colorScheme)) {
            Section {
                DailyReminderView(viewModel: self.dailyReminderViewModel)
            }
        }
        .navigationTitle("Notifications")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#Preview {
    NavigationStack {
        NotificationCenterView()
    }
    .environmentObject(DailyReminderViewModel.preview())
}
