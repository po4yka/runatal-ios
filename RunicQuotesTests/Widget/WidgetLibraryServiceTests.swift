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
        let service = WidgetLibraryService(modelContainer: context.container)
        let timeline = try await self.timeline(using: service, collection: .all)
        let widget = try #require(timeline.entries.first?.quote)
        #expect(timeline.entries.count == 2)
        #expect(timeline.entries.last?.quote == widget)
        #expect(widget.presentation?.currentTranslation == nil)
        #expect(widget.presentation?.savedArtifact == nil)
        #expect(widget.savedMetadata == nil)
        #expect(widget.presentation?.primarySourceLabel == cached.primaryEvidenceLabel)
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
        let daily = try await self.timeline(using: service, collection: .stoic, date: date)
        #expect(daily.entries.count == 2)
        for entry in daily.entries {
            #expect(entry.quote?.id == quotes[AppConstants.dailyQuoteIndex(for: entry.date, totalQuotes: quotes.count)].id)
        }
        for _ in 0 ..< 8 {
            let random = try await self.timeline(using: service, collection: .stoic, mode: .random)
            #expect(random.entries.count == 2)
            for entry in random.entries {
                let quote = try #require(entry.quote)
                #expect(ids.contains(quote.id))
            }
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
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try await self.timeline(using: service, collection: .all, date: date)
        let quote = try #require(first.entries.first?.quote)
        let repository = SwiftDataQuoteRepository(modelContext: context)
        _ = try repository.hideQuote(id: quote.id)
        #expect(first.entries.first?.quote == quote)
        let next = try await self.timeline(using: service, collection: .all, date: date)
        let refreshed = try #require(next.entries.first?.quote)
        #expect(refreshed.id != quote.id)
    }

    private func timeline(
        using service: WidgetLibraryService,
        collection: QuoteCollection,
        mode: WidgetMode = .daily,
        date: Date = .now,
    ) async throws -> WidgetTimelineData {
        let configuration = WidgetDisplayConfiguration(collection: collection, script: .elder, widgetMode: mode, widgetStyle: nil, showsDecorativeGlyphs: nil)
        return try await WidgetTimelineGenerator(now: { date }).generateTimeline(for: configuration, service: service)
    }
}

extension WidgetLibraryServiceTests {
    @Test
    func personalPassagesMustStillMatchTheStoreWhenTheTimelineIsReady() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let service = WidgetLibraryService(modelContainer: context.container)
        let passage = try repository.createQuote(textLatin: "My passage", author: "Author", source: nil, collection: .tolkien)
        try service.validatePersonalSelection([passage, passage])
        let edited = try repository.updateQuote(id: passage.id, textLatin: "Revised passage", author: "Author", source: nil, collection: .tolkien)
        #expect(throws: QuoteRepositoryError.quoteNotFound) { try service.validatePersonalSelection([passage]) }
        try service.validatePersonalSelection([edited])
        _ = try repository.hideQuote(id: edited.id)
        #expect(throws: QuoteRepositoryError.quoteNotFound) { try service.validatePersonalSelection([edited]) }
        let deleted = try repository.softDeleteQuote(id: edited.id)
        try repository.eraseQuote(deleted)
        #expect(throws: QuoteRepositoryError.quoteNotFound) { try service.validatePersonalSelection([edited]) }
    }

    @Test
    func firstWidgetAfterUpgradeClassifiesExistingCatalogEditsBeforeDisplay() async throws {
        let context = try TestSupport.makeModelContext()
        _ = try TestSupport.makeSeededRepository(in: context)
        let preferences = try UserPreferences.getOrCreate(in: context)
        preferences.catalogIdentityVersion = "v1"
        let quotes = try context.fetch(FetchDescriptor<Quote>()).filter { $0.collection == .tolkien }
        let edited = try #require(quotes.first)
        edited.textLatin = "My personal edit"
        for other in quotes.dropFirst() {
            other.isHidden = true
        }
        try context.save()
        let service = WidgetLibraryService(modelContainer: context.container)
        await #expect(throws: QuoteRepositoryError.noQuotesAvailable) {
            try await self.timeline(using: service, collection: .tolkien)
        }
        let settings = SwiftDataUserPreferencesRepository(modelContext: context)
        try settings.apply([.widgetIncludesPersonal(true)])
        let timeline = try await self.timeline(using: service, collection: .tolkien)
        #expect(timeline.entries.compactMap { $0.quote?.id } == [edited.id, edited.id])
        #expect(timeline.entries.allSatisfy { $0.quote?.isPersonal == true })
    }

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
        await #expect(throws: QuoteRepositoryError.self) { try await self.timeline(using: service, collection: .tolkien) }
        try settings.apply([.widgetIncludesPersonal(true)])
        for mode in [WidgetMode.daily, .random] {
            let configuration = WidgetDisplayConfiguration(collection: .tolkien, script: .elder, widgetMode: mode, widgetStyle: nil, showsDecorativeGlyphs: nil)
            let timeline = try await WidgetTimelineGenerator().generateTimeline(for: configuration, service: service)
            #expect(timeline.entries.compactMap { $0.quote?.id } == [personal.id, personal.id])
        }
        #expect(try await provider.previewQuote(in: .tolkien, includesPersonal: true)?.id == personal.id)
        try settings.apply([.resetReadingSettings])
        await #expect(throws: QuoteRepositoryError.self) { try await self.timeline(using: service, collection: .tolkien) }
    }
}
