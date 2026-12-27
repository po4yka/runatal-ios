//
//  TranslationCacheFreshnessTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.repository))
struct TranslationCacheFreshnessTests {
    @Test
    func cacheLookupRequiresCurrentEngineDatasetAndQuoteSource() throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let text = "The wolf hunts at night"
        let quote = try quotes.createQuote(textLatin: text, author: "Audit", source: nil, collection: .stoic)
        let service = HistoricalTranslationService()
        let current = service.translate(text: text, script: .younger, fidelity: .strict)
        let translations = SwiftDataTranslationRepository(modelContext: context, translationService: service)
        let oldEngine = TestSupport.makeTranslationResult(sourceText: text, engineVersion: "obsolete-engine", datasetVersion: current.datasetVersion)
        try translations.cache(result: oldEngine, for: quote.id, sourceText: text)
        #expect(try translations.latestTranslation(for: quote.id, script: .younger) == nil)
        let oldDataset = TestSupport.makeTranslationResult(sourceText: text, engineVersion: current.engineVersion, datasetVersion: "obsolete-dataset")
        try translations.cache(result: oldDataset, for: quote.id, sourceText: text)
        #expect(try translations.latestTranslation(for: quote.id, script: .younger) == nil)
        try translations.cache(result: current, for: quote.id, sourceText: text)
        #expect(try translations.latestTranslation(for: quote.id, script: .younger)?.sourceText == text)
        let editedContext = ModelContext(context.container)
        let model = try #require(editedContext.fetch(FetchDescriptor<Quote>()).first)
        model.textLatin = "Changed source"
        try editedContext.save()
        #expect(try translations.latestTranslation(for: quote.id, script: .younger) == nil)
        #expect(throws: TranslationCacheError.self) { try translations.cache(result: current, for: quote.id, sourceText: text) }
        #expect(throws: QuoteRepositoryError.self) { try translations.cache(result: current, for: UUID(), sourceText: text) }
    }

    @Test
    func staleTranslationCannotRecreateErasedOrEditedContent() throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        for erase in [false, true] {
            let result = TestSupport.makeTranslationResult(sourceText: "Private passage")
            let original = try quotes.createQuote(textLatin: result.sourceText, author: "Reader", source: nil, collection: .stoic)
            let pending = ModelContext(context.container)
            pending.autosaveEnabled = false
            try SwiftDataTranslationRepository.stage(results: [result], for: original.id, sourceText: original.textLatin, in: pending)
            if erase {
                try quotes.eraseQuote(quotes.softDeleteQuote(id: original.id))
            } else {
                _ = try quotes.updateQuote(id: original.id, textLatin: "Replacement", author: "Reader", source: nil, collection: .stoic)
            }
            #expect(try !SwiftDataTranslationRepository.commitIfCurrent(pending, sources: [original.id: original.textLatin]))
            #expect(!pending.hasChanges)
            #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<TranslationRecord>()) == 0)
        }
    }

    @Test
    func concurrentEraseDiscardsStagedRepairsButRetainsHealthyLookupResults() throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let erased = try quotes.createQuote(textLatin: "wolf", author: "Reader", source: nil, collection: .stoic)
        let healthy = try quotes.createQuote(textLatin: "king", author: "Reader", source: nil, collection: .stoic)
        let service = HistoricalTranslationService()
        let repair = service.translate(text: erased.textLatin, script: .younger)
        let trusted = service.translate(text: healthy.textLatin, script: .younger)
        try SwiftDataTranslationRepository(modelContext: context).cache(result: trusted, for: healthy.id, sourceText: healthy.textLatin)
        let pending = ModelContext(context.container)
        pending.autosaveEnabled = false
        try SwiftDataTranslationRepository.stage(results: [repair], for: erased.id, sourceText: erased.textLatin, in: pending)
        try quotes.eraseQuote(quotes.softDeleteQuote(id: erased.id))

        let results = try SwiftDataTranslationRepository.finalizeLookup(
            [erased.id: repair, healthy.id: trusted], repairedSources: [erased.id: erased.textLatin], in: pending,
        )
        #expect(results.count == 1)
        #expect(results[healthy.id]?.glyphOutput == trusted.glyphOutput)
        #expect(results[erased.id] == nil)
        #expect(!pending.hasChanges)
        let persisted = try ModelContext(context.container).fetch(FetchDescriptor<TranslationRecord>())
        #expect(persisted.map(\.quoteID) == [healthy.id])
    }

    @Test
    func migrationRemovesOrphanedAndReplacedSourcesButKeepsCurrentResults() throws {
        let context = try TestSupport.makeModelContext()
        let quote = Quote(textLatin: "Current text", author: "Reader", isUserGenerated: true)
        context.insert(quote)
        let valid = TestSupport.makeTranslationResult(sourceText: quote.textLatin)
        let stale = TestSupport.makeTranslationResult(sourceText: "Old private text", script: .elder)
        try context.insert(TranslationRecord(result: valid, quoteID: quote.id))
        try context.insert(TranslationRecord(result: stale, quoteID: quote.id))
        for _ in 0 ..< 129 {
            try context.insert(TranslationRecord(result: stale, quoteID: UUID()))
        }
        try context.save()
        try SwiftDataQuoteRepository(modelContext: context).seedIfNeeded()
        let records = try ModelContext(context.container).fetch(FetchDescriptor<TranslationRecord>())
        #expect(records.map(\.quoteID) == [quote.id])
        #expect(records.first?.sourceText == quote.textLatin)
    }

    @Test
    func currentUnavailableResultSupersedesObsoleteSupportWithoutOverwritingSavedArtifact() async throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let text = "волк ночью"
        let old = TestSupport.makeTranslationResult(sourceText: text, engineVersion: "obsolete-engine", datasetVersion: "obsolete-dataset")
        let quote = try quotes.createQuote(
            textLatin: text, author: "Audit", source: nil, collection: .stoic,
            storedRunic: RunicTextBundle(elder: nil, younger: "USER-SAVED-EXACT", cirth: nil), translations: [old],
        )
        let translations = SwiftDataTranslationRepository(modelContext: context)
        try await translations.backfillAllQuotes()
        let latest = try #require(try translations.latestTranslation(for: quote.id, script: .younger))
        #expect(latest.resolutionStatus == .unavailable)
        #expect(!latest.isAvailable)
        let preserved = try #require(try quotes.quote(id: quote.id))
        #expect(preserved.runicYounger == "USER-SAVED-EXACT")
        let metadata = try #require(preserved.storedTranslationMetadataData)
        let artifact = try JSONDecoder().decode([TranslationResult].self, from: metadata)
        #expect(artifact.first?.engineVersion == old.engineVersion)
        #expect(artifact.first?.sourceText == text)
    }
}
