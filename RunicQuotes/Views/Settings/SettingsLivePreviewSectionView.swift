//
//  SettingsLivePreviewSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct SettingsLivePreviewSectionView: View {
    @ObservedObject var viewModel: SettingsViewModel
    let palette: AppThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(self.viewModel.livePreviewRunicText)
                .runicTextStyle(
                    script: self.viewModel.state.selectedScript,
                    font: self.viewModel.state.selectedFont,
                    style: .title2,
                    minSize: 22,
                    maxSize: 40,
                )
                .foregroundStyle(self.palette.runeText)
                .fixedSize(horizontal: false, vertical: true)
            Text(self.viewModel.livePreviewLatinText)
                .font(.system(.title3, design: .serif))
                .foregroundStyle(self.palette.textPrimary)
            Text("\(self.viewModel.state.selectedScript.displayName) · \(self.viewModel.state.selectedFont.displayName)")
                .font(.subheadline)
                .foregroundStyle(self.palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview")
        .accessibilityValue("\(self.viewModel.livePreviewLatinText) \(self.viewModel.state.selectedScript.displayName), \(self.viewModel.state.selectedFont.displayName)")
        .accessibilityIdentifier("settings_live_preview")
    }
}
