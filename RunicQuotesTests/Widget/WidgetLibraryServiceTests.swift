//
//  WidgetLibraryServiceTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.widget))
struct WidgetLibraryServiceTests {
    @Test
    func widgetUsesTheSameApprovedHistoricalPresentationAsHome() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let quote = try #require(try repository.allQuotes().first { $0.textLatin == "Harja" })
        let cached = HistoricalTranslationService().translate(text: quote.textLatin, script: .elder, fidelity: .strict)
        #expect(cached.isAvailable)
        try SwiftDataTranslationRepository(modelContext: context).cache(result: cached, for: quote.id, sourceText: quote.textLatin)
        for other in try repository.allQuotes() where other.id != quote.id {
            _ = try repository.hideQuote(id: other.id)
        }
        let widget = try await WidgetLibraryService(modelContainer: context.container).snapshot(for: .all).quoteOfTheDay(for: .elder, date: Date())
        #expect(widget.runicRendering(for: .elder).text == "ᚺᚨᚱᛃᚨ")
        #expect(widget.runicRendering(for: .elder).source == .structuredTranslation)
        #expect(widget.runicRendering(for: .elder).evidenceTier == .attested)
    }

    @Test
    func dailyAndRandomEntriesUseTheResolvedCollectionInTheRealStore() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let service = WidgetLibraryService(modelContainer: context.container)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let quotes = try repository.allQuotes().filter(QuoteCollection.stoic.contains)
        let ids = Set(quotes.map(\.id))
        let snapshot = try await service.snapshot(for: .stoic)
        let daily = try await snapshot.quoteOfTheDay(for: .elder, date: date)
        #expect(daily.id == quotes[AppConstants.dailyQuoteIndex(for: date, totalQuotes: quotes.count)].id)
        for _ in 0 ..< 8 {
            let random = try await snapshot.randomQuote(for: .elder)
            #expect(ids.contains(random.id))
        }
    }

    @Test
    func emptySelectedCollectionDoesNotFallBackToOtherVisiblePassages() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        for quote in try repository.allQuotes().filter(QuoteCollection.stoic.contains) {
            _ = try repository.hideQuote(id: quote.id)
        }
        #expect(try !repository.allQuotes().isEmpty)
        let service = WidgetLibraryService(modelContainer: context.container)
        for mode in [WidgetMode.daily, .random] {
            let configuration = WidgetDisplayConfiguration(collection: .stoic, script: .elder, widgetMode: mode, widgetStyle: nil, showsDecorativeGlyphs: nil)
            await #expect(throws: QuoteRepositoryError.self) {
                try await WidgetTimelineGenerator().generateTimeline(for: configuration, service: service)
            }
        }
    }

    @Test
    func firstTimelineSeedsOnceAndNextTimelineSeesLibraryChanges() async throws {
        let context = try TestSupport.makeModelContext()
        let service = WidgetLibraryService(modelContainer: context.container)
        let first = try await service.snapshot(for: .all)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let quote = try await first.quoteOfTheDay(for: .elder, date: date)
        let repository = SwiftDataQuoteRepository(modelContext: context)
        _ = try repository.hideQuote(id: quote.id)
        let sameSnapshot = try await first.quoteOfTheDay(for: .elder, date: date)
        #expect(sameSnapshot.id == quote.id)
        let next = try await service.snapshot(for: .all)
        let refreshed = try await next.quoteOfTheDay(for: .elder, date: date)
        #expect(refreshed.id != quote.id)
    }
}

extension WidgetLibraryServiceTests {
    @Test
    func personalPassagesRequireOptInForBothEntriesAndPreview() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let settings = SwiftDataUserPreferencesRepository(modelContext: context)
        let service = WidgetLibraryService(modelContainer: context.container)
        let provider = QuoteProvider(modelContainer: context.container)
        let personal = try repository.createQuote(textLatin: "Personal passage", author: "Reader", source: nil, collection: .tolkien)
        for quote in try repository.allQuotes() where quote.collection == .tolkien && quote.id != personal.id {
            _ = try repository.hideQuote(id: quote.id)
        }
        #expect(try await provider.previewQuote(in: .tolkien, includesPersonal: false) == nil)
        await #expect(throws: QuoteRepositoryError.self) { try await service.snapshot(for: .tolkien) }
        try settings.apply([.widgetIncludesPersonal(true)])
        for mode in [WidgetMode.daily, .random] {
            let configuration = WidgetDisplayConfiguration(collection: .tolkien, script: .elder, widgetMode: mode, widgetStyle: nil, showsDecorativeGlyphs: nil)
            let timeline = try await WidgetTimelineGenerator().generateTimeline(for: configuration, service: service)
            #expect(timeline.entries.compactMap { $0.quote?.id } == [personal.id, personal.id])
        }
        #expect(try await provider.previewQuote(in: .tolkien, includesPersonal: true)?.id == personal.id)
        try settings.apply([.resetReadingSettings])
        await #expect(throws: QuoteRepositoryError.self) { try await service.snapshot(for: .tolkien) }
    }
}
