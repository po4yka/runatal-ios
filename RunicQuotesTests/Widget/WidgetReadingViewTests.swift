//
//  WidgetReadingViewTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    import Foundation
    @testable import RunicQuotes
    import SwiftUI
    import Testing
    import UIKit
    import WidgetKit

    @MainActor
    @Suite(.serialized, .tags(.widget))
    struct WidgetReadingViewTests {
        @Test
        func voiceOverKeepsTheEvidenceSourceAndWarningsInReadingOrder() {
            var quote = QuoteData(from: Quote(textLatin: "Harja", author: "Inscription"))
            quote.presentationScript = .elder
            quote.presentation = ResolvedRunicPresentation(
                warnings: ["Saved assessment", "Review the source"],
                text: "— ᚺᚨᚱᛃᚨ", source: .savedHistoricalArtifact,
                evidenceTier: .attested, primarySourceLabel: "Vimose comb",
            )
            let passage = WidgetPassage(entry: self.entry(quote), quote: quote)
            #expect(passage.firstRune == "ᚺ")
            #expect(passage.runesFirst)
            #expect(passage.needsWarning)
            #expect(passage.accessibilityLabel == "Harja. Inscription. Elder Futhark. Saved structured result. Recorded evidence: Attested. Vimose comb. Saved assessment. Review the source")
        }

        @Test
        func privateUseGlyphsAreShownOnlyForSupportedCirthEncoding() throws {
            let model = Quote(textLatin: "Original", author: "Reader")
            model.runicCirth = "ᚱ \u{E080}"
            let known = QuoteData(from: model)
            let passage = WidgetPassage(entry: self.entry(known, script: .cirth), quote: known)
            #expect(passage.firstRune == "\u{E080}")
            #expect(passage.runesFirst)
            model.cirthEncodingRaw = "unknown"
            let unknown = QuoteData(from: model)
            let fallback = WidgetPassage(entry: self.entry(unknown, script: .cirth), quote: unknown)
            #expect(fallback.firstRune == nil)
            #expect(!fallback.runesFirst)
            #expect(fallback.needsWarning)
            #expect(fallback.disclosure == "Runes unavailable")
            #expect(fallback.accessibilityLabel.hasPrefix("Original. Reader. Cirth (Angerthas). Runes unavailable"))
            #expect(!fallback.accessibilityLabel.contains("\u{E080}"))
            let warning = try #require(fallback.rendering.warnings.first)
            #expect(fallback.accessibilityLabel.contains(warning))
        }

        @Test(arguments: [
            WidgetFamily.systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
        func eachFamilyDistinguishesPassagesAndBothLibraryFailures(family: WidgetFamily) throws {
            let quote = self.translatedQuote()
            let passage = try self.render(self.entry(quote), in: family)
            let empty = try self.render(self.entry(nil, status: .emptyLibrary), in: family)
            let failed = try self.render(self.entry(nil, status: .unavailable), in: family)
            #expect(passage != empty)
            #expect(passage != failed)
            #expect(empty != failed)
            #expect(try self.render(self.entry(quote, status: .unavailable), in: family) == failed)
            #expect(try self.render(self.entry(quote, status: .preview), in: family) == passage)

            let originalFirst = self.entry(quote, style: .translationFirst)
            let original = try self.render(originalFirst, in: family)
            if family == .accessoryCircular {
                #expect(original == passage)
            } else {
                #expect(original != passage)
            }

            let unreadable = QuoteData(
                id: quote.id, textLatin: quote.textLatin, author: quote.author,
                runicElder: nil, runicYounger: nil, runicCirth: "\u{E080}", cirthEncodingRaw: "unknown",
            )
            let warning = try self.render(self.entry(unreadable, script: .cirth), in: family, accessible: true)
            let accessiblePassage = try self.render(self.entry(quote), in: family, accessible: true)
            #expect(warning != accessiblePassage)
        }

        @Test
        func circularWidgetUsesABookWhenTheOutputHasNoRune() throws {
            var quote = self.translatedQuote()
            quote.presentation = ResolvedRunicPresentation(
                text: " … ", source: .liveTransliteration, evidenceTier: nil, primarySourceLabel: nil,
            )
            let passage = WidgetPassage(entry: self.entry(quote), quote: quote)
            #expect(passage.firstRune == nil)
            #expect(!passage.needsWarning)
            let expected = ImageRenderer(content: Image(systemName: "book").frame(width: 64, height: 64))
            let actual = ImageRenderer(content: CircularWidgetView(passage: passage).frame(width: 64, height: 64))
            let bookImage = try #require(expected.uiImage?.pngData())
            #expect(actual.uiImage?.pngData() == bookImage)
        }

        private func translatedQuote() -> QuoteData {
            var quote = QuoteData(from: Quote(textLatin: "Harja", author: "Inscription"))
            let result = HistoricalTranslationService().translate(text: quote.textLatin, script: .elder, fidelity: .strict)
            quote.presentationScript = .elder
            quote.presentation = ResolvedRunicPresentation(
                text: result.glyphOutput, source: .structuredTranslation,
                evidenceTier: result.evidenceTier, primarySourceLabel: result.primaryEvidenceLabel,
            )
            return quote
        }

        private func entry(
            _ quote: QuoteData?,
            status: WidgetEntryStatus = .quote,
            script: RunicScript = .elder,
            style: WidgetStyle = .runeFirst,
        ) -> WidgetTimelineEntryData {
            WidgetTimelineEntryData(
                status: status, date: .distantPast, quote: quote, script: script,
                font: script == .cirth ? .cirth : .noto, theme: .obsidian, widgetMode: .daily,
                widgetStyle: style, showsDecorativeGlyphs: style == .runeFirst,
            )
        }

        private func render(_ entry: WidgetTimelineEntryData, in family: WidgetFamily, accessible: Bool = false) throws -> Data {
            let size = switch family {
            case .accessoryCircular: CGSize(width: 64, height: 64)
            case .accessoryInline: CGSize(width: 220, height: 24)
            case .accessoryRectangular: CGSize(width: 160, height: 72)
            case .systemSmall: CGSize(width: 158, height: 158)
            case .systemMedium: CGSize(width: 338, height: 158)
            default: CGSize(width: 338, height: 354)
            }
            let view = WidgetReadingView(entry: entry, family: family, isAppPreview: !accessible)
                .environment(\.dynamicTypeSize, accessible ? .accessibility5 : .large)
                .environment(\.colorScheme, accessible ? .dark : .light)
                .frame(width: size.width, height: size.height)
            let image = try #require(ImageRenderer(content: view).uiImage)
            #expect(image.size == size)
            return try #require(image.pngData())
        }
    }
#endif
