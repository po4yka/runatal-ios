//
//  ShareCardContent.swift
//  RunicQuotes
//
//  Created by Claude on 08.10.26.
//

import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

/// Both the preview and the exported image use the same passage and source notes.
struct ShareCardContent: View, Equatable {
    let runicText: String
    let latinText: String
    let author: String
    let script: RunicScript
    let font: RunicFont
    var warnings: [String] = []
    var isRunicRenderingAvailable = true
    let style: ShareCardStyle
    let presentationSource: RunicPresentationSource
    let evidenceTier: TranslationEvidenceTier?
    let primarySourceLabel: String?
    var passageSource: String?
    var theme: AppTheme = .obsidian

    private var palette: AppThemePalette {
        .themed(self.theme, for: self.style == .dark ? .dark : .light)
    }

    private var isLongPassage: Bool {
        self.latinText.count > 2000 || self.runicText.count > 2000
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(self.script.displayName).fixedSize()
                    Spacer(minLength: DesignTokens.Spacing.xs)
                    Text("Runatal").fixedSize()
                }
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    Text(self.script.displayName)
                    Text("Runatal")
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(self.palette.accent)
            if self.isRunicRenderingAvailable {
                Text(self.runicText)
                    .accessibilityLabel(RuneInfo.spokenReading(self.runicText, script: self.script))
                    .runicTextStyle(script: self.script, font: self.font, style: .title2, minSize: 20, maxSize: 32)
                    .foregroundStyle(self.palette.runeText)
            } else {
                Text("Runic rendering unavailable")
                    .font(.callout)
                    .foregroundStyle(self.palette.textSecondary)
            }
            Text(self.latinText)
                .font(.system(self.isLongPassage ? .body : .title2, design: .serif))
                .foregroundStyle(self.palette.textPrimary)
                .lineSpacing(DesignTokens.Spacing.xxs)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(self.author)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(self.palette.textPrimary)
                if let passageSource, !passageSource.isEmpty, passageSource != self.author {
                    Text(passageSource)
                        .font(.footnote)
                        .foregroundStyle(self.palette.textSecondary)
                }
            }
            if self.latinText.count <= 260 {
                CoastEngraving(palette: self.palette)
            }
            self.disclosure
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(self.palette.background)
        .environment(\.colorScheme, self.style == .dark ? .dark : .light)
    }

    private var disclosure: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Rectangle().fill(self.palette.separator).frame(height: 1)
            Text(self.presentationSource.shareDisclosureTitle)
                .fontWeight(.semibold)
                .padding(.top, DesignTokens.Spacing.xs)
            if let evidenceTier {
                Text(self.presentationSource.evidenceLabel(evidenceTier))
            }
            if let primarySourceLabel {
                Text(primarySourceLabel)
            }
            if !self.warnings.isEmpty {
                Text(self.warnings.joined(separator: "\n"))
            }
        }
        .font(.footnote)
        .foregroundStyle(self.palette.textSecondary)
    }
}

#if canImport(UIKit)
    @MainActor
    extension ShareCardContent {
        /// Measure the full layout before allocating the bitmap. Very tall cards use the text share path.
        func exportImage(displayScale: CGFloat) -> UIImage? {
            let width = self.isLongPassage ? AppConstants.shareSnapshotWidth : 400
            let renderer = ImageRenderer(content: self.frame(width: width))
            var measured = CGSize.zero
            renderer.render { size, _ in measured = size }
            guard measured.width.isFinite, measured.height.isFinite, measured.width > 0, measured.height > 0 else { return nil }
            // Reserve rounding space for the final pixel dimensions. Limit the bitmap to 8 megapixels.
            let scale = min(
                displayScale,
                8191 / max(measured.width, measured.height),
                (7_980_000 / (measured.width * measured.height)).squareRoot(),
            )
            guard scale >= 0.5 else { return nil }
            renderer.scale = scale
            return renderer.uiImage
        }
    }
#endif
