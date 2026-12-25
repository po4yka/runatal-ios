//
//  SettingsScriptSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct SettingsScriptSectionView: View {
    let selectedScript: RunicScript
    let palette: AppThemePalette
    let select: (RunicScript) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text("Default script")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(RunicScript.allCases) { script in
                self.scriptRow(script)
            }
        }
        .foregroundStyle(self.palette.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_script_section")
    }

    private func scriptRow(_ script: RunicScript) -> some View {
        let selected = self.selectedScript == script
        return Button {
            self.select(script)
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                if !self.dynamicTypeSize.isAccessibilitySize {
                    Text(RunicTransliterator.transliterate("rune", to: script).glyphOutput)
                        .runicTextStyle(script: script, font: RunicFontConfiguration.recommendedFont(for: script), style: .body, minSize: 16, maxSize: 22)
                        .foregroundStyle(self.palette.textSecondary)
                        .fixedSize()
                }
                Text(script.displayName)
                    .fixedSize(horizontal: false, vertical: true)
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
        .accessibilityLabel("\(script.displayName) script")
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityIdentifier("settings_script_\(script.rawValue)")
    }
}
