//
//  WidgetAccessoryViews.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

#if os(iOS)

    import SwiftUI

    /// Resolve the stored output once for the visible passage, warning and VoiceOver text.
    struct WidgetPassage {
        let entry: WidgetTimelineEntryData
        let quote: QuoteData
        let rendering: ResolvedRunicPresentation

        init(entry: WidgetTimelineEntryData, quote: QuoteData) {
            self.entry = entry
            self.quote = quote
            self.rendering = quote.runicRendering(for: entry.script)
        }

        var runesFirst: Bool {
            self.entry.widgetStyle == .runeFirst && self.rendering.isRenderable
        }

        var fontName: String {
            RunicFontConfiguration.fontName(for: self.entry.script, font: self.entry.font)
        }

        var firstRune: String? {
            guard self.rendering.isRenderable else { return nil }
            let range = self.entry.script.unicodeRange ?? 0xE080 ... 0xE0C1
            return self.rendering.text.unicodeScalars.first(where: { range.contains($0.value) }).map { String($0) }
        }

        var disclosure: String {
            self.rendering.isRenderable ? self.rendering.source.shareDisclosureTitle : "Runes unavailable"
        }

        var accessibilityLabel: String {
            var lines = [self.quote.textLatin, self.quote.author, self.entry.script.displayName, self.disclosure]
            if let tier = self.rendering.evidenceTier {
                lines.append(self.rendering.source.evidenceLabel(tier))
            }
            if let source = self.rendering.primarySourceLabel {
                lines.append(source)
            }
            lines.append(contentsOf: self.rendering.warnings)
            return lines.joined(separator: ". ")
        }
    }

    struct CircularWidgetView: View {
        let passage: WidgetPassage

        var body: some View {
            if !self.passage.rendering.warnings.isEmpty || !self.passage.rendering.isRenderable {
                Image(systemName: "exclamationmark.triangle")
            } else if let rune = self.passage.firstRune {
                Text(rune)
                    .font(.custom(self.passage.fontName, size: 34))
                    .lineLimit(1)
            } else {
                Image(systemName: "book")
            }
        }
    }

    struct RectangularWidgetView: View {
        let passage: WidgetPassage

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if self.passage.runesFirst {
                    Text(self.passage.rendering.text)
                        .font(.custom(self.passage.fontName, size: 16, relativeTo: .caption))
                        .lineLimit(1)
                }
                Text(self.passage.quote.textLatin)
                    .font(.system(.caption, design: .serif))
                    .lineLimit(self.passage.runesFirst ? 1 : 2)
                HStack(spacing: DesignTokens.Spacing.xxs) {
                    if !self.passage.rendering.warnings.isEmpty {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    Text(self.passage.disclosure).lineLimit(1)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .layoutPriority(1)
            }
        }
    }

    struct InlineWidgetView: View {
        let passage: WidgetPassage

        var body: some View {
            if !self.passage.rendering.warnings.isEmpty || !self.passage.rendering.isRenderable {
                Text("\(Image(systemName: "exclamationmark.triangle")) \(self.passage.disclosure)")
            } else if self.passage.runesFirst {
                Text(self.passage.rendering.text)
                    .font(.custom(self.passage.fontName, size: 13, relativeTo: .caption))
                    .lineLimit(1)
            } else {
                Text(self.passage.quote.textLatin)
                    .lineLimit(1)
            }
        }
    }
#endif
