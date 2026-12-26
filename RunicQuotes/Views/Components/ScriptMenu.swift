//
//  ScriptMenu.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

/// One alphabet menu for the reader, the catalogue and Studio.
struct ScriptMenu: View {
    @Binding var selectedScript: RunicScript
    let identifier: String
    var makeDefault: (() -> Void)?

    var body: some View {
        Menu {
            ForEach(RunicScript.allCases) { script in
                Button {
                    guard self.selectedScript != script else { return }
                    self.selectedScript = script
                } label: {
                    if self.selectedScript == script {
                        Label(script.displayName, systemImage: "checkmark")
                    } else {
                        Text(script.displayName)
                    }
                }
                .accessibilityAddTraits(self.selectedScript == script ? .isSelected : [])
                .accessibilityIdentifier("script_option_\(script.translationScriptName)")
            }
            if let makeDefault {
                Divider()
                Button("Make \(self.selectedScript.displayName) the default", systemImage: "checkmark.circle", action: makeDefault)
            }
        } label: {
            HStack(spacing: DesignTokens.Spacing.xxs) {
                Text(self.selectedScript.displayName)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Script")
        .accessibilityInputLabels([Text(self.selectedScript.displayName), Text("Script")])
        .accessibilityValue(self.selectedScript.displayName)
        .accessibilityIdentifier(self.identifier)
        .sensoryFeedback(.selection, trigger: self.selectedScript)
    }
}

struct FontSelector: View {
    @Binding var selectedFont: RunicFont
    let availableFonts: [RunicFont]
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            ForEach(self.availableFonts) { font in
                Button {
                    guard self.selectedFont != font else { return }
                    self.selectedFont = font
                } label: {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Text(self.sample(for: font))
                            .font(.custom(RunicFontConfiguration.fontName(for: font == .cirth ? .cirth : .elder, font: font), size: 22, relativeTo: .body))
                            .foregroundStyle(self.palette.runeText)
                            .accessibilityHidden(true)
                        Text(font.displayName)
                            .foregroundStyle(self.palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if self.selectedFont == font {
                            Image(systemName: "checkmark")
                                .foregroundStyle(self.palette.accent)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(font.displayName)
                .accessibilityAddTraits(self.selectedFont == font ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: self.selectedFont)
    }

    private func sample(for font: RunicFont) -> String {
        let sample = font == .cirth ? "\u{E080}\u{E081}\u{E082}" : "ᚠᚢᚦ"
        return self.dynamicTypeSize.isAccessibilitySize ? String(sample.prefix(1)) : sample
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }
}

#Preview {
    ScriptMenu(selectedScript: .constant(.elder), identifier: "preview_script_selector")
}
