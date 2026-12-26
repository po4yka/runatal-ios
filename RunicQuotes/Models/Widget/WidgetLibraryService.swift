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

    func snapshot(for configuration: EffectiveWidgetConfiguration, dates: [Date]) async throws -> [QuoteData] {
        let provider = QuoteProvider(modelContainer: self.modelContainer)
        // The widget may launch before the updated app. Classify legacy edits
        // before selecting any content for the Lock Screen.
        let context = ModelContext(self.modelContainer)
        let version = try context.fetch(FetchDescriptor<UserPreferences>()).first?.catalogIdentityVersion
        if try version != QuoteCatalogUpgrade.identityVersion || context.fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 0 {
            try await provider.seedIfNeeded()
        }
        let quotes = try await provider.widgetQuotes(
            in: configuration.collection,
            includesPersonal: configuration.includesPersonal,
            mode: configuration.widgetMode,
            dates: dates,
        )
        let script = configuration.script
        // Only the app writes cache repairs. The user can erase a passage during this read.
        let translations = TranslationProvider(modelContainer: self.modelContainer) {
            SwiftDataTranslationRepository(modelContext: $0, persistsRepairs: false)
        }
        let cache = try await translations.latestTranslations(for: Array(Set(quotes.map(\.id))), script: script)
        try self.validatePersonalSelection(quotes)
        var resolved: [UUID: QuoteData] = [:]
        return quotes.map { quote in
            if let data = resolved[quote.id] { return data }
            var presentation = RunicPresentationResolver.resolve(RunicPresentationInput(quote: quote, script: script), currentCache: cache[quote.id])
            // The entry needs the visible result and disclosure, but no token or provenance payloads.
            presentation.savedArtifact = nil
            presentation.currentTranslation = nil
            let data = QuoteData(from: quote, presentation: presentation, script: script)
            resolved[quote.id] = data
            return data
        }
    }

    /// The app can edit, hide or erase a passage while the widget resolves translations.
    func validatePersonalSelection(_ quotes: [QuoteRecord]) throws {
        let personal = quotes.filter(\.isPersonal)
        guard !personal.isEmpty else { return }
        let ids = personal.map(\.id)
        let descriptor = FetchDescriptor<Quote>(predicate: #Predicate { ids.contains($0.id) && $0.catalogAlias == nil })
        let current = try ModelContext(self.modelContainer).fetch(descriptor).map(QuoteRecord.init(from:))
        guard personal.allSatisfy({ current.contains($0) }) else { throw QuoteRepositoryError.quoteNotFound }
    }
}

/// Share a successful container bootstrap across widget instances. Each request still reads fresh data.
actor WidgetTimelineServiceStore<Service: WidgetTimelineServicing> {
    private let makeService: @Sendable () throws -> Service
    private var cachedService: Service?

    init(makeService: @escaping @Sendable () throws -> Service) {
        self.makeService = makeService
    }

    func service() throws -> Service {
        if let cachedService { return cachedService }
        let service = try self.makeService()
        self.cachedService = service
        return service
    }
}
