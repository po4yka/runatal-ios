//
//  QuoteTimelineProviderTests.swift
//  RunicQuotes
//
//  Created by Claude on 30.10.25.
//

import Foundation
@testable import RunicQuotes
import Testing

/// Widget extension binaries do not export symbols for direct unit testing, so these tests
/// validate the shared RunicQuotes types that power widget behaviour.
@Suite(.tags(.widget))
struct QuoteTimelineProviderTests {
    @Test
    func privacyRedactionRemovesThePassageAndItsLinkOnlyForPersonalEntries() {
        let personal = Quote(textLatin: "My private text", author: "Reader", isUserGenerated: true)
        for quote in [QuoteData(from: personal), QuoteData(from: QuoteRecord(from: personal)), .sample] {
            let entry = WidgetTimelineEntryData(
                date: .now, quote: quote, script: .elder, font: .noto, theme: .obsidian,
                widgetMode: .daily, widgetStyle: .runeFirst, showsDecorativeGlyphs: true,
            )
            #expect(entry.forDisplay(redactingPersonal: false) == entry)
            let redacted = entry.forDisplay(redactingPersonal: true)
            if quote.id == personal.id {
                #expect(redacted == nil)
            } else {
                #expect(redacted == entry)
            }
        }
    }

    @Test
    func unsupportedGlyphsKeepTheOriginalAndWarningAccessible() throws {
        let quote = QuoteData(
            id: UUID(),
            textLatin: "Fortune favors the bold.",
            author: "Virgil",
            runicElder: nil,
            runicYounger: nil,
            runicCirth: "\u{E080}",
            cirthEncodingRaw: "unknown",
        )
        let entry = WidgetTimelineEntryData(
            date: .now,
            quote: quote,
            script: .cirth,
            font: .cirth,
            theme: .obsidian,
            widgetMode: .daily,
            widgetStyle: .runeFirst,
            showsDecorativeGlyphs: true,
        )
        let passage = WidgetPassage(entry: entry, quote: quote)
        let warning = try #require(passage.rendering.warnings.first)
        #expect(passage.needsWarning)
        #expect(!passage.runesFirst)
        #expect(passage.firstRune == nil)
        #expect(passage.accessibilityLabel.contains(quote.textLatin))
        #expect(passage.accessibilityLabel.contains(quote.author))
        #expect(passage.accessibilityLabel.contains(warning))
        #expect(!passage.accessibilityLabel.contains("\u{E080}"))
    }

    @Test
    func runicScriptCasesExistAndAreIdentifiable() {
        let scripts: [RunicScript] = [.elder, .younger, .cirth]
        #expect(scripts.count == 3)
        #expect(RunicScript.elder.id == RunicScript.elder.rawValue)
        #expect(RunicScript.younger.id == RunicScript.younger.rawValue)
        #expect(RunicScript.cirth.id == RunicScript.cirth.rawValue)
        #expect(RunicScript.allCases.count == 3)
    }

    @Test
    func dailyQuoteIndexIsStableAndBounded() {
        let stableDate = Date(timeIntervalSinceReferenceDate: 0)
        let stableIndex = AppConstants.dailyQuoteIndex(for: stableDate, totalQuotes: 100)

        #expect(stableIndex == AppConstants.dailyQuoteIndex(for: stableDate, totalQuotes: 100))

        let boundedIndex = AppConstants.dailyQuoteIndex(for: .now, totalQuotes: 50)
        #expect(boundedIndex >= 0)
        #expect(boundedIndex < 50)
    }

    @Test
    func quoteCollectionIncludesAllCase() {
        #expect(!QuoteCollection.allCases.isEmpty)
        #expect(QuoteCollection.allCases.contains(.all))
    }

    @Test
    func deepLinkAndQuoteDataSupportWidgetRoutingAndFallback() throws {
        let id = UUID()
        let parsed = try #require(DeepLink.from(url: DeepLink.openQuote(id: id, script: .elder, mode: .daily, collection: .all).url))
        let quote = QuoteData(
            id: UUID(),
            textLatin: "Fortune favors the bold.",
            author: "Virgil",
            runicElder: "ᚠᛟᚱᛏᚢᚾᛖ",
            runicYounger: nil,
            runicCirth: nil,
        )

        #expect(parsed == .openQuote(id: id, script: .elder, mode: .daily, collection: .all))
        #expect(quote.runicRendering(for: .elder).text == "ᚠᛟᚱᛏᚢᚾᛖ")
        #expect(quote.runicRendering(for: .younger).text == RunicTransliterator.transliterate(quote.textLatin, to: .younger).glyphOutput)
    }
}
