//
//  WidgetReadingView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

#if os(iOS)
    import SwiftUI
    import WidgetKit

    struct WidgetReadingView: View {
        let entry: WidgetTimelineEntryData
        let family: WidgetFamily
        var isAppPreview = false
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.widgetRenderingMode) private var renderingMode
        @Environment(\.showsWidgetContainerBackground) private var showsBackground

        var body: some View {
            if self.entry.status.isPresentingQuote, let quote = self.entry.quote {
                let passage = WidgetPassage(entry: self.entry, quote: quote)
                self.content(passage)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(passage.accessibilityLabel)
            } else {
                self.status
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(self.entry.status.title)
                    .accessibilityIdentifier("widget_library_status")
            }
        }

        @ViewBuilder
        private func content(_ passage: WidgetPassage) -> some View {
            switch self.family {
            case .accessoryCircular:
                CircularWidgetView(passage: passage)
            case .accessoryRectangular:
                RectangularWidgetView(passage: passage)
            case .accessoryInline:
                InlineWidgetView(passage: passage)
            default:
                WidgetPage(passage: passage, family: self.family, palette: self.palette)
            }
        }

        @ViewBuilder
        private var status: some View {
            switch self.family {
            case .accessoryCircular:
                Image(systemName: self.entry.status == .emptyLibrary ? "book.closed" : "exclamationmark.triangle")
            case .accessoryInline:
                Text(self.shortStatus)
                    .lineLimit(1)
            case .accessoryRectangular:
                self.statusTitle
            default:
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                        Text(self.entry.status.title)
                            .font(DesignTokens.Typography.sectionTitle)
                        Text("Open Runatal to check your library.")
                            .font(.caption)
                            .foregroundStyle(self.palette?.textSecondary ?? .secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    self.statusTitle
                }
                .foregroundStyle(self.palette?.textPrimary ?? .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        private var shortStatus: LocalizedStringKey {
            self.entry.status == .emptyLibrary ? "No passages" : "Library unavailable"
        }

        private var statusTitle: some View {
            ViewThatFits(in: .vertical) {
                Text(self.entry.status.title).fixedSize(horizontal: false, vertical: true)
                Text(self.shortStatus)
            }
            .font(.caption.weight(.semibold))
        }

        private var palette: AppThemePalette? {
            // Use system ink when WidgetKit supplies the background or tints the content.
            guard self.isAppPreview || (self.renderingMode == .fullColor && self.showsBackground) else { return nil }
            return .themed(self.entry.theme, for: self.colorScheme)
        }
    }

    private struct WidgetPage: View {
        let passage: WidgetPassage
        let family: WidgetFamily
        let palette: AppThemePalette?

        private var small: Bool { self.family == .systemSmall }
        private var large: Bool { self.family == .systemLarge }

        var body: some View {
            ViewThatFits(in: .vertical) {
                if self.large, self.palette != nil {
                    self.page(illustrated: true, bilingual: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !self.small {
                    self.page(illustrated: false, bilingual: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if self.large {
                    self.page(illustrated: false, bilingual: true, compact: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
                self.page(illustrated: false, bilingual: false)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                    self.excerpt
                        .lineLimit(self.large ? 4 : 2)
                    self.disclosure
                }
                .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.xxs) {
                    self.warning
                    self.excerpt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }

        private func page(illustrated: Bool, bilingual: Bool, compact: Bool = false) -> some View {
            let primaryLines = self.large ? (compact ? 3 : 5) : (self.small ? 3 : 2)
            let secondaryLines = self.large ? (compact ? 3 : 5) : 1
            return VStack(alignment: .leading, spacing: self.large && !compact ? DesignTokens.Spacing.sm : DesignTokens.Spacing.xxs) {
                self.scriptLabel
                self.excerpt.lineLimit(primaryLines)
                if bilingual, self.passage.runesFirst {
                    self.original.lineLimit(secondaryLines)
                } else if bilingual, self.passage.rendering.isRenderable {
                    self.runes.lineLimit(secondaryLines)
                }
                Text(self.passage.quote.author)
                    .foregroundStyle(self.palette?.textSecondary ?? .secondary)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                if self.large, let source = self.passage.rendering.primarySourceLabel {
                    Text(source)
                        .font(.caption2)
                        .foregroundStyle(self.palette?.textSecondary ?? .secondary)
                        .lineLimit(2)
                }
                if illustrated, let palette {
                    CoastEngraving(palette: palette)
                }
                self.disclosure
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private var scriptLabel: some View {
            HStack(spacing: DesignTokens.Spacing.xxs) {
                if self.passage.entry.showsDecorativeGlyphs, let mark = self.passage.firstRune {
                    Text(mark)
                        .font(.custom(self.passage.fontName, size: 14, relativeTo: .caption))
                }
                Text(self.passage.entry.script.displayName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(self.palette?.accent ?? .primary)
            .widgetAccentable()
        }

        @ViewBuilder
        private var excerpt: some View {
            if self.passage.runesFirst {
                self.runes
            } else {
                self.original
            }
        }

        private var runes: some View {
            Text(self.passage.rendering.text)
                .font(.custom(self.passage.fontName, size: self.large ? 23 : 18, relativeTo: .body))
                .foregroundStyle(self.palette?.runeText ?? .primary)
        }

        private var original: some View {
            Text(self.passage.quote.textLatin)
                .font(.system(self.large ? .title3 : .callout, design: .serif))
                .foregroundStyle(self.palette?.textPrimary ?? .primary)
        }

        private var disclosure: some View {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.xxs) {
                self.warning
                Text(self.passage.disclosure)
                    .lineLimit(self.small ? 2 : 1)
            }
            .font(.caption2)
            .foregroundStyle(self.palette?.textSecondary ?? .secondary)
        }

        @ViewBuilder
        private var warning: some View {
            if self.passage.needsWarning {
                Image(systemName: "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundStyle(self.palette?.textSecondary ?? .secondary)
            }
        }
    }

#endif
