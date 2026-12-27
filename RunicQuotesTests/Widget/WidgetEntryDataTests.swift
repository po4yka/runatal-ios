//
//  WidgetEntryDataTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.tags(.widget))
struct WidgetEntryDataTests {
    @Test
    func snapshotRetainsEachStoredScriptAndRedactsUnverifiedOrEditedContent() throws {
        let quote = Quote(textLatin: "Reader", author: "Author")
        quote.runicElder = "ᚱ"
        quote.runicYounger = "ᛦ"
        quote.runicCirth = "\u{E080}"
        let legacy = QuoteData(from: quote)
        quote.builtInID = "catalog"
        let catalog = QuoteData(from: quote)
        quote.isUserGenerated = true
        quote.textLatin = "Changed"
        let edited = QuoteData(from: quote)

        #expect(legacy.textLatin == "Reader")
        #expect(edited.textLatin == "Changed")
        for data in [legacy, catalog, edited] {
            let restored = try JSONDecoder().decode(QuoteData.self, from: JSONEncoder().encode(data))
            #expect(restored == data)
            #expect(restored.id == quote.id)
            #expect(restored.author == "Author")
            #expect(restored.runicRendering(for: .elder).text == "ᚱ")
            #expect(restored.runicRendering(for: .younger).text == "ᛦ")
            #expect(restored.runicRendering(for: .cirth).isRenderable)
            #expect(restored.runicRendering(for: .cirth).text == "\u{E080}")
            let entry = WidgetTimelineEntryData(
                date: .distantPast, quote: restored, script: .cirth, font: .cirth, theme: .obsidian,
                widgetMode: .random, widgetStyle: .translationFirst, showsDecorativeGlyphs: false,
            )
            #expect(entry.forDisplay(redactingPersonal: false) == entry)
            #expect(entry.forDisplay(redactingPersonal: true) == (data == catalog ? entry : nil))
        }
        #expect(legacy.isPersonal && edited.isPersonal)
        #expect(!catalog.isPersonal)
    }

    @Test
    func libraryFailuresNeverExposeSampleContentOrAPassageLink() throws {
        let requested = Date(timeIntervalSinceReferenceDate: 30)
        let generator = WidgetTimelineGenerator(now: { .distantPast })
        for (status, title) in [
            (WidgetEntryStatus.emptyLibrary, "No passages in this collection"),
            (.unavailable, "Library temporarily unavailable"),
        ] {
            let fallback = generator.fallbackTimeline(at: requested, status: status)
            let entry = try #require(fallback.entries.first)
            #expect(entry.date == requested)
            #expect(entry.status == status)
            #expect(!entry.status.isPresentingQuote)
            #expect(entry.status.title == title)
            #expect(entry.quote == nil)
            #expect(entry.forDisplay(redactingPersonal: true)?.destination == .openApp)
            #expect(fallback.reloadPolicy == .after(requested.addingTimeInterval(3600)))
        }
        for status in [WidgetEntryStatus.quote, .preview] {
            #expect(status.isPresentingQuote)
            #expect(status.title == "Runatal")
        }
    }

    @Test(arguments: [0, 1, 3])
    func timelineRejectsRowsThatCannotBePairedWithTheRequestedDates(count: Int) async {
        let service = IncompleteSnapshotService(quotes: Array(QuoteData.samples.prefix(count)))
        let configuration = WidgetDisplayConfiguration(script: nil, widgetMode: nil, widgetStyle: nil, showsDecorativeGlyphs: nil)
        do {
            _ = try await WidgetTimelineGenerator().generateTimeline(for: configuration, service: service)
            Issue.record("Expected a failure for \(count) quotes and two dates")
        } catch QuoteRepositoryError.quoteNotFound {
            // A partial timeline could assign a passage to the wrong date.
        } catch {
            Issue.record(error)
        }
    }

    @Test
    func randomRefreshUsesElapsedTimeAcrossTheRepeatedHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let first = try #require(ISO8601DateFormatter().date(from: "2026-11-01T01:30:00-04:00"))
        let second = WidgetTimelineGenerator(calendar: calendar).nextUpdateDate(after: first, mode: .random)
        #expect(calendar.component(.hour, from: second) == 1)
        #expect(calendar.component(.minute, from: second) == 30)
        #expect(second.timeIntervalSince(first) == 3600)
        #expect(calendar.timeZone.secondsFromGMT(for: second) == -5 * 3600)
    }
}

private struct IncompleteSnapshotService: WidgetTimelineServicing {
    let quotes: [QuoteData]

    func loadPreferences() -> UserPreferencesSnapshot { UserPreferencesSnapshot() }

    func snapshot(for configuration: EffectiveWidgetConfiguration, dates: [Date]) async -> [QuoteData] {
        self.quotes
    }
}
