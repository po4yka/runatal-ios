//
//  CollectionShelfRow.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct CollectionShelfRow: View {
    let palette: AppThemePalette
    let title: String
    let count: Int
    let excerpt: String?
    var installed = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.title)
                .font(.system(.title2, design: .serif, weight: .semibold))
                .foregroundStyle(self.palette.textPrimary)
            if let excerpt {
                Text(excerpt)
                    .font(.body)
                    .lineLimit(4)
                    .foregroundStyle(self.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DesignTokens.Spacing.md) { self.details }
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) { self.details }
            }
            .font(.subheadline)
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var details: some View {
        Text(self.count == 1 ? "1 quote" : "\(self.count) quotes")
            .foregroundStyle(self.palette.textSecondary)
        if self.installed {
            Label("Installed", systemImage: "checkmark")
                .foregroundStyle(self.palette.accent)
        }
    }
}
