//
//  SettingsAccessibilitySectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct SettingsAccessibilitySectionView: View {
    let palette: AppThemePalette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("Accessibility")
                .font(DesignTokens.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            LabeledContent("Reduce Transparency", value: self.reduceTransparency ? "On" : "Off")
            LabeledContent("Reduce Motion", value: self.reduceMotion ? "On" : "Off")
            Text("To change these options, go to Accessibility in system settings.")
                .font(.footnote)
                .foregroundStyle(self.palette.textSecondary)
        }
        .foregroundStyle(self.palette.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings_accessibility_section")
    }
}
