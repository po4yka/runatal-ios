//
//  QuoteListRow.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

/// The original text is the common index for all scripts and reading modes.
struct QuoteListRow: View {
    let palette: AppThemePalette
    let quoteText: String
    let author: String

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.quoteText)
                .font(.system(.title3, design: .serif))
                .foregroundStyle(self.palette.textPrimary)
                .lineSpacing(DesignTokens.Spacing.xxs)
                .fixedSize(horizontal: false, vertical: true)
            Text(self.author)
                .font(.subheadline)
                .foregroundStyle(self.palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }
}
