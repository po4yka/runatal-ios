//
//  SettingsWidgetSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI
import TipKit

struct SettingsWidgetSectionView: View {
    @ObservedObject var viewModel: SettingsViewModel
    let palette: AppThemePalette
    let tipRefreshID: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("Widgets")
                .font(DesignTokens.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            Text("These defaults apply until you choose a different option on a widget.")
                .font(.footnote)
                .foregroundStyle(self.palette.textSecondary)
            RunicInlineTip(
                tip: SettingsWidgetConfigurationTip(),
                palette: self.palette,
                refreshID: self.tipRefreshID,
                accessibilityIdentifier: "tip_settings_widget_configuration",
            )

            LabeledContent("Passage") {
                Picker("Passage", selection: Binding(
                    get: { self.viewModel.state.widgetMode },
                    set: { self.viewModel.updateWidgetMode($0); self.recordWidgetAdjustment() },
                )) {
                    ForEach(WidgetMode.allCases) { mode in
                        Text(mode.displayName)
                            .tag(mode)
                            .accessibilityIdentifier("settings_widget_mode_\(mode.rawValue)")
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .accessibilityIdentifier("settings_widget_mode")
            }
            LabeledContent("Show first") {
                Picker("Show first", selection: Binding(
                    get: { self.viewModel.state.widgetStyle },
                    set: { self.viewModel.updateWidgetStyle($0); self.recordWidgetAdjustment() },
                )) {
                    ForEach(WidgetStyle.allCases) { style in
                        Text(style == .runeFirst ? "Runes" : "Original")
                            .tag(style)
                            .accessibilityIdentifier("settings_widget_style_\(style.rawValue.replacing(" ", with: "_"))")
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .accessibilityIdentifier("settings_widget_style")
            }
            Toggle("Show decorative rune", isOn: Binding(
                get: { self.viewModel.state.widgetDecorativeGlyphsEnabled },
                set: { self.viewModel.updateWidgetDecorativeGlyphsEnabled($0); self.recordWidgetAdjustment() },
            ))
            .accessibilityIdentifier("settings_widget_glyph")
            #if os(iOS)
                NavigationLink {
                    WidgetPreviewView(viewModel: self.viewModel)
                } label: {
                    Label("Preview widgets", systemImage: "rectangle.on.rectangle")
                        .foregroundStyle(self.palette.accent)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("settings_widget_preview")
            #endif
        }
        .foregroundStyle(self.palette.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_widget_section")
    }

    private func recordWidgetAdjustment() {
        guard self.viewModel.state.errorMessage == nil else { return }
        FeatureDiscoveryEvents.settingsAdjustedWidget.sendDonation()
        SettingsWidgetConfigurationTip().invalidate(reason: .actionPerformed)
    }
}
