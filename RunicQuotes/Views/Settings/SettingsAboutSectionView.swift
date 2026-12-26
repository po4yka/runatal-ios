//
//  SettingsAboutSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct SettingsAboutSectionView: View {
    let palette: AppThemePalette
    let showTipsAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("About")
                .font(DesignTokens.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                LabeledContent("Version", value: version)
            }
            LabeledContent("Scripts", value: RunicScript.allCases.count, format: .number)
            LabeledContent("Fonts", value: RunicFont.allCases.count, format: .number)
            Button(action: self.showTipsAgain) {
                Text("Show tips again")
                    .foregroundStyle(self.palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("settings_show_tips_again_button")
        }
        .foregroundStyle(self.palette.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_about_section")
    }
}
