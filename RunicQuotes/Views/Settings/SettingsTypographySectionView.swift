//
//  SettingsTypographySectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI
import TipKit

struct SettingsTypographySectionView: View {
    @ObservedObject var viewModel: SettingsViewModel
    let palette: AppThemePalette
    let tipRefreshID: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text("Font")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                FontSelector(
                    selectedFont: Binding(
                        get: { self.viewModel.state.selectedFont },
                        set: { self.viewModel.updateFont($0) },
                    ),
                    availableFonts: self.viewModel.availableFonts,
                )
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings_font_section")

            RunicInlineTip(
                tip: SettingsTypographyPresetTip(),
                palette: self.palette,
                refreshID: self.tipRefreshID,
                accessibilityIdentifier: "tip_settings_typography_preset",
            )
            DisclosureGroup {
                ForEach(self.viewModel.recommendedPresets) { preset in
                    self.presetButton(preset)
                }
            } label: {
                Text("Reading presets").frame(minHeight: 44)
            }
        }
        .foregroundStyle(self.palette.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_typography_section")
    }

    private func presetButton(_ preset: ReadingPreset) -> some View {
        let selected = self.viewModel.state.selectedScript == preset.script && self.viewModel.state.selectedFont == preset.font
        return Button {
            self.viewModel.applyPreset(preset)
            guard self.viewModel.state.errorMessage == nil else { return }
            FeatureDiscoveryEvents.settingsAppliedPreset.sendDonation()
            SettingsTypographyPresetTip().invalidate(reason: .actionPerformed)
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    Text(preset.displayName)
                    Text("\(preset.script.displayName) · \(preset.font.displayName)")
                        .font(.subheadline)
                        .foregroundStyle(self.palette.textSecondary)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").foregroundStyle(self.palette.accent)
                }
            }
            .padding(.vertical, DesignTokens.Spacing.xs)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityIdentifier("settings_preset_\(preset.rawValue.replacing(" ", with: "_"))")
    }
}
