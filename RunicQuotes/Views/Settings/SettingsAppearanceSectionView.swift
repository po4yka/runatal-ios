//
//  SettingsAppearanceSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct SettingsAppearanceSectionView: View {
    @ObservedObject var viewModel: SettingsViewModel
    let palette: AppThemePalette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var size
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text("Appearance")
                .font(.headline)
                .foregroundStyle(self.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(AppTheme.allCases) { theme in self.themeButton(theme) }
            Divider()
            Button { self.viewModel.restoreLastUsedPreset() } label: {
                Text("Restore last preset").frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(!self.viewModel.canRestoreLastPreset)
            .accessibilityIdentifier("settings_restore_preset_button")
            Button { self.confirmReset = true } label: {
                Text("Reset reading and widget settings")
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(self.viewModel.isAtDefaults)
            .accessibilityIdentifier("settings_reset_defaults_button")
            .confirmationDialog("Reset reading and widget settings?", isPresented: self.$confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { self.viewModel.resetToDefaults() }
                Button("Cancel", role: .cancel) {}
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_appearance_section")
    }

    private func themeButton(_ theme: AppTheme) -> some View {
        let sample = AppThemePalette.themed(theme, for: self.colorScheme)
        let selected = self.viewModel.state.selectedTheme == theme
        return Button {
            self.viewModel.updateTheme(theme)
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                if !self.size.isAccessibilitySize {
                    HStack(spacing: 0) {
                        sample.background
                        sample.textPrimary
                        sample.accent
                    }
                    .frame(width: 54, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.xs))
                    .overlay(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.xs).strokeBorder(self.palette.separator))
                    .accessibilityHidden(true)
                }
                Text(theme.displayName)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(self.palette.textPrimary)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(self.palette.accent)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.displayName) theme")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityIdentifier("settings_theme_\(theme.rawValue.replacing(" ", with: "_"))")
    }
}
