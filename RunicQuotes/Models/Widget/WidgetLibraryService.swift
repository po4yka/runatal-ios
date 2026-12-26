//
//  WidgetLibraryService.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import SwiftData

struct WidgetLibraryService: WidgetTimelineServicing {
    private let modelContainer: ModelContainer

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    func loadPreferences() throws -> UserPreferencesSnapshot {
        try SwiftDataUserPreferencesRepository(modelContext: ModelContext(self.modelContainer)).snapshot()
    }

    func snapshot(for collection: QuoteCollection) async throws -> any WidgetQuoteSelecting {
        let provider = QuoteProvider(modelContainer: self.modelContainer)
        // The widget can run before the first app launch. After import, the app
        // owns catalog upgrades and migrations, including erased catalog rows.
        if try ModelContext(self.modelContainer).fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 0 {
            try await provider.seedIfNeeded()
        }
        let personal = try self.loadPreferences().widgetIncludesPersonal
        let quotes = try await provider.widgetQuotes(in: collection, includesPersonal: personal)
        guard !quotes.isEmpty else { throw QuoteRepositoryError.noQuotesAvailable }
        return WidgetLibrarySnapshot(quotes: quotes, translations: TranslationProvider(modelContainer: self.modelContainer))
    }
}

/// One immutable selection pool for both entries. Each new timeline reads a fresh pool.
private struct WidgetLibrarySnapshot: WidgetQuoteSelecting {
    let quotes: [QuoteRecord]
    let translations: TranslationProvider

    func quoteOfTheDay(for script: RunicScript, date: Date) async throws -> QuoteData {
        let index = AppConstants.dailyQuoteIndex(for: date, totalQuotes: self.quotes.count)
        return try await self.presentationData(for: self.quotes[index], script: script)
    }

    func randomQuote(for script: RunicScript) async throws -> QuoteData {
        guard let quote = self.quotes.randomElement() else { throw QuoteRepositoryError.noQuotesAvailable }
        return try await self.presentationData(for: quote, script: script)
    }

    private func presentationData(for quote: QuoteRecord, script: RunicScript) async throws -> QuoteData {
        let cache = try await self.translations.latestTranslation(for: quote.id, script: script)
        var presentation = RunicPresentationResolver.resolve(RunicPresentationInput(quote: quote, script: script), currentCache: cache)
        // The widget needs the result/disclosure rather than the full token/provenance artifact payload.
        presentation.savedArtifact = nil
        return QuoteData(from: quote, presentation: presentation, script: script)
    }
}
