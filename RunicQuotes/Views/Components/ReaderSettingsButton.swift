//
//  ReaderSettingsButton.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

struct ReaderSettingsButton: View {
    var body: some View {
        Button("Settings", systemImage: "slider.horizontal.3") {
            NotificationCenter.default.post(name: .switchToSettingsTab, object: nil)
        }
        .labelStyle(.iconOnly)
        .accessibilityIdentifier("settings_tab")
    }
}
