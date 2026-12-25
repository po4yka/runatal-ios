//
//  ReaderSettingsButton.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

@MainActor
protocol ReaderActions: AnyObject, Sendable {
    func openSettings()
    func read(_ collection: QuoteCollection)
}

extension EnvironmentValues {
    @Entry var readerActions: ReaderActions?
}

struct ReaderSettingsButton: View {
    @Environment(\.readerActions) private var readerActions

    var body: some View {
        Button("Settings", systemImage: "slider.horizontal.3") {
            self.readerActions?.openSettings()
        }
        .labelStyle(.iconOnly)
        .accessibilityIdentifier("settings_tab")
    }
}
