//
//  QuoteRepository.swift
//  RunicQuotes
//
//  Created by Claude on 30.09.25.
//

import Foundation
import SwiftData

// swiftlint:disable function_parameter_count

/// Protocol defining the quote repository interface
protocol QuoteRepository: Sendable {
    /// Seed the database with initial quotes if needed
    func seedIfNeeded() throws

    /// Get the quote of the day for a specific script
    func quoteOfTheDay(for script: RunicScript) throws -> QuoteRecord

    /// Get a random quote for a specific script
    func randomQuote(for script: RunicScript) throws -> QuoteRecord

    func allQuotes() throws -> [QuoteRecord]
    func libraryQuotes() throws -> [LibraryQuote]
    /// One coherent snapshot of visible and archived records for presentation.
    func readingLibraryQuotes() throws -> [QuoteRecord]

    /// Get a quote by identifier regardless of archive state.
    func quote(id: UUID) throws -> QuoteRecord?

    /// Get hidden and soft-deleted quotes.
    func archivedQuotes() throws -> [QuoteRecord]

    /// Create a new user-generated quote and return its record.
    func createQuote(
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle?,
        translations: [TranslationResult],
    ) throws -> QuoteRecord

    /// Update an existing quote by ID.
    func updateQuote(
        id: UUID,
        original: QuoteRecord?,
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle?,
    ) throws -> QuoteRecord

    func moveQuote(id: UUID, to collection: QuoteCollection) throws -> QuoteRecord

    /// Hide a quote without deleting it.
    func hideQuote(id: UUID) throws -> QuoteRecord

    /// Soft delete a quote.
    func softDeleteQuote(id: UUID, deletedAt: Date) throws -> QuoteRecord

    /// Restore a hidden or soft-deleted quote.
    func restoreQuote(id: UUID) throws -> QuoteRecord

    /// Permanently erase a quote and any cached translations.
    func eraseQuote(_ confirmed: QuoteRecord) throws

    /// Purge soft-deleted quotes older than the supplied date.
    func purgeDeletedQuotes(before cutoffDate: Date) throws -> Int
}

/// Share only the container. Each operation creates its own context and returns value records.
final class SwiftDataQuoteRepository: QuoteRepository {
    typealias Commit = @Sendable (ModelContext) throws -> Void

    private let modelContainer: ModelContainer
    private let commit: Commit
    private let catalogLoader: @Sendable () throws -> [QuoteCatalogEntry]
    private let transliterator = RunicTransliterator.self

    init(
        modelContext: ModelContext,
        commit: @escaping Commit = { try $0.save() },
        catalogLoader: @escaping @Sendable () throws -> [QuoteCatalogEntry] = QuoteSeedCatalog.load,
    ) {
        self.modelContainer = modelContext.container
        self.commit = commit
        self.catalogLoader = catalogLoader
    }

    private func makeContext() -> ModelContext {
        let context = ModelContext(self.modelContainer)
        context.autosaveEnabled = false
        return context
    }

    /// UI editors and the model actor use separate contexts. Serialize the read, check and commit.
    private static let writeLock = NSLock()

    private func transaction<T>(_ body: (ModelContext) throws -> T) throws -> T {
        Self.writeLock.lock()
        defer { Self.writeLock.unlock() }
        let context = self.makeContext()
        do {
            let result = try body(context)
            if context.hasChanges { try self.commit(context) }
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Seeding

    func seedIfNeeded() throws {
        let catalog = try self.catalogLoader()
        guard Set(catalog.map(\.id)).count == catalog.count, catalog.allSatisfy({ !$0.id.isEmpty }) else {
            throw QuoteRepositoryError.invalidSeedData
        }
        try self.transaction { context in
            let receipts = try context.fetch(FetchDescriptor<QuoteSeedReceipt>())
            let quotes = try context.fetch(QuoteCatalogUpgrade.candidates(includeUnidentified: receipts.isEmpty))
            let preferences = try context.fetch(FetchDescriptor<UserPreferences>())
            let legacyLibrary = try receipts.isEmpty && (
                quotes.contains { $0.builtInID == nil }
                    || preferences.contains { $0.catalogIdentityVersion == nil }
                    || (context.fetchCount(FetchDescriptor<TranslationBackfillState>())) > 0
            )
            var knownIDs = Set(receipts.map(\.seedID))
            if legacyLibrary {
                try self.adoptLegacyLibrary(quotes: quotes, knownIDs: &knownIDs, in: context)
            }
            for entry in catalog where !knownIDs.contains(entry.id) {
                let quote = Quote(textLatin: entry.textLatin, author: entry.author, collection: entry.collection)
                quote.id = QuoteSeedReceipt.stableQuoteID(for: entry.id)
                quote.builtInID = entry.id
                quote.source = entry.source
                self.applyStoredRunic(to: quote, textLatin: entry.textLatin, storedRunic: nil)
                context.insert(quote)
                context.insert(QuoteSeedReceipt(seedID: entry.id, quoteID: quote.id))
            }
            for quote in quotes {
                LegacyGeneratedRuneMigration.upgradeElder(quote, render: self.transliterator.transliterate)
                LegacyGeneratedRuneMigration.upgradeYounger(quote, render: self.transliterator.transliterate)
                LegacyGeneratedRuneMigration.upgradeNormalization(quote, render: self.transliterator.transliterate)
            }
            LegacyGeneratedRuneMigration.upgradeOriginalCirth(quotes, render: self.transliterator.transliterate)
            for quote in quotes {
                LegacyCirthEncodingMigration.upgrade(quote)
            }
            try QuoteCatalogUpgrade.stage(entries: catalog, quotes: quotes, in: context)
            try QuotePackInstaller.stageLegacyInstalls(preferences: preferences, in: context)
            for preference in preferences where preference.catalogIdentityVersion != "v1" {
                preference.catalogIdentityVersion = "v1"
            }
        }
    }

    private func adoptLegacyLibrary(quotes: [Quote], knownIDs: inout Set<String>, in context: ModelContext) throws {
        let legacy = try QuoteSeedCatalog.legacyIdentities()
        var candidates = Dictionary(grouping: quotes.reversed().filter { !$0.isUserGenerated && $0.builtInID == nil }) {
            QuoteSeedCatalog.identity(textLatin: $0.textLatin, author: $0.author)
        }
        // Unknown edited rows remain intact. Missing baseline IDs are recorded as erased rather than reimported.
        for entry in legacy {
            let key = QuoteSeedCatalog.identity(textLatin: entry.textLatin, author: entry.author)
            knownIDs.insert(entry.id)
            let match = candidates[key]?.popLast()
            if let match {
                match.builtInID = entry.id
                if QuoteCollection(rawValue: match.collectionRaw ?? "") == nil {
                    match.collection = entry.collection
                }
            }
            context.insert(QuoteSeedReceipt(seedID: entry.id, quoteID: match?.id))
        }
    }

    func quoteOfTheDay(for script: RunicScript) throws -> QuoteRecord {
        let context = self.makeContext()
        let count = try QuoteQueries.count(in: context)
        guard count > 0 else { throw QuoteRepositoryError.noQuotesAvailable }
        let quote = try QuoteQueries.quote(at: AppConstants.dailyQuoteIndex(totalQuotes: count), in: context)
        try self.ensureTransliteration(for: quote, script: script, in: context)
        return QuoteRecord(from: quote)
    }

    func randomQuote(for script: RunicScript) throws -> QuoteRecord {
        let context = self.makeContext()
        let count = try QuoteQueries.count(in: context)
        guard count > 0 else { throw QuoteRepositoryError.noQuotesAvailable }
        let quote = try QuoteQueries.quote(at: Int.random(in: 0 ..< count), in: context)
        try self.ensureTransliteration(for: quote, script: script, in: context)
        return QuoteRecord(from: quote)
    }

    func allQuotes() throws -> [QuoteRecord] {
        try QuoteQueries.visible(in: self.makeContext()).map(QuoteRecord.init(from:))
    }

    func libraryQuotes() throws -> [LibraryQuote] {
        try self.makeContext().fetch(QuoteQueries.libraryDescriptor()).compactMap(LibraryQuote.init(from:))
    }

    func readingLibraryQuotes() throws -> [QuoteRecord] {
        try self.makeContext().fetch(FetchDescriptor<Quote>(sortBy: [SortDescriptor(\.createdAt)])).map(QuoteRecord.init(from:))
    }

    func quote(id: UUID) throws -> QuoteRecord? {
        try self.fetchQuote(id: id, in: self.makeContext()).map(QuoteRecord.init(from:))
    }

    func archivedQuotes() throws -> [QuoteRecord] {
        let descriptor = FetchDescriptor<Quote>(
            predicate: #Predicate { $0.isHidden || $0.isSoftDeleted },
            sortBy: [SortDescriptor(\.createdAt)],
        )
        return try self.makeContext().fetch(descriptor).map(QuoteRecord.init(from:))
    }

    func createQuote(
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle? = nil,
        translations: [TranslationResult] = [],
    ) throws -> QuoteRecord {
        try QuoteInputValidation.validate(text: textLatin, author: author, source: source, collection: collection)
        let record = try self.transaction { context in
            let quote = Quote(textLatin: textLatin, author: author, collection: collection, isUserGenerated: true)
            quote.source = source
            self.applyStoredRunic(to: quote, textLatin: textLatin, storedRunic: storedRunic)
            quote.savedScriptRaw = storedRunic?.savedScript?.rawValue
            quote.savedAsTransliteration = storedRunic?.savedScript != nil && translations.isEmpty
            context.insert(quote)
            try SwiftDataTranslationRepository.stage(results: translations, for: quote, in: context)
            let artifacts = translations.filter(\.isAvailable)
            if !artifacts.isEmpty {
                quote.storedTranslationMetadataData = try JSONEncoder().encode(artifacts)
            }
            return QuoteRecord(from: quote)
        }
        if !translations.isEmpty {
            self.notifyTranslationChange(for: record.id)
        }
        self.notifyLibraryChange()
        return record
    }

    func updateQuote(
        id: UUID,
        original: QuoteRecord? = nil,
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle? = nil,
    ) throws -> QuoteRecord {
        try QuoteInputValidation.validate(text: textLatin, author: author, source: source, collection: collection)
        let record = try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            guard !quote.isHidden, !quote.isSoftDeleted else { throw QuoteRepositoryError.conflictingEdit }
            let draft = QuoteEdit(text: textLatin, author: author, source: source, collection: collection)
            let change = try draft.merging(original: original, current: quote)
            let textChanged = quote.textLatin != change.text
            if textChanged {
                quote.translationBackfillSignature = nil
                quote.translationBackfillSourceText = nil
                try SwiftDataTranslationRepository.stageDeletion(for: id, in: context)
            }
            quote.textLatin = change.text
            quote.author = change.author
            quote.source = change.source
            quote.collection = change.collection
            if textChanged {
                quote.savedScriptRaw = nil
                quote.savedAsTransliteration = nil
                quote.storedTranslationMetadataData = nil
                self.applyStoredRunic(to: quote, textLatin: change.text, storedRunic: storedRunic)
            }
            return QuoteRecord(from: quote)
        }
        self.notifyTranslationChange(for: id)
        self.notifyLibraryChange()
        return record
    }

    func moveQuote(id: UUID, to collection: QuoteCollection) throws -> QuoteRecord {
        guard collection != .all else { throw QuoteInputError.invalidCollection }
        let record = try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            quote.collection = collection
            return QuoteRecord(from: quote)
        }
        self.notifyLibraryChange()
        return record
    }

    func hideQuote(id: UUID) throws -> QuoteRecord {
        let record = try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            guard !quote.isSoftDeleted else { throw QuoteRepositoryError.conflictingEdit }
            quote.isHidden = true
            quote.deletionID = UUID()
            quote.deletedAt = nil
            return QuoteRecord(from: quote)
        }
        self.notifyLibraryChange()
        return record
    }

    func softDeleteQuote(id: UUID, deletedAt: Date = Date()) throws -> QuoteRecord {
        let record = try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            guard !quote.isSoftDeleted else { throw QuoteRepositoryError.conflictingEdit }
            quote.isSoftDeleted = true
            quote.isHidden = false
            quote.deletionID = UUID()
            quote.deletedAt = deletedAt
            return QuoteRecord(from: quote)
        }
        self.notifyLibraryChange()
        return record
    }

    func restoreQuote(id: UUID) throws -> QuoteRecord {
        try self.restoreQuote(id: id, original: nil)
    }

    func restoreQuote(id: UUID, original: QuoteRecord?) throws -> QuoteRecord {
        let record = try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            if let original, QuoteRecord(from: quote) != original { throw QuoteRepositoryError.conflictingEdit }
            quote.isHidden = false
            quote.isSoftDeleted = false
            quote.deletionID = nil
            quote.deletedAt = nil
            return QuoteRecord(from: quote)
        }
        self.notifyLibraryChange()
        return record
    }

    func eraseQuote(_ confirmed: QuoteRecord) throws {
        let id = confirmed.id
        try self.transaction { context in
            let quote = try self.requireQuote(id: id, in: context)
            guard quote.isSoftDeleted, QuoteRecord(from: quote) == confirmed else { throw QuoteRepositoryError.conflictingEdit }
            context.delete(quote)
            try SwiftDataTranslationRepository.stageDeletion(for: id, in: context)
            try self.pruneSavedQuotes([id], in: context)
            try self.markCatalogErased([id], in: context)
        }
        self.notifyTranslationChange(for: id)
        self.notifyLibraryChange()
    }

    func purgeDeletedQuotes(before cutoffDate: Date) throws -> Int {
        let ids = try self.transaction { context in
            let descriptor = FetchDescriptor<Quote>(
                predicate: #Predicate { $0.isSoftDeleted && ($0.deletedAt ?? cutoffDate) < cutoffDate },
            )
            let quotes = try context.fetch(descriptor)
            let ids = Set(quotes.map(\.id))
            for quote in quotes {
                let id = quote.id
                context.delete(quote)
                try SwiftDataTranslationRepository.stageDeletion(for: id, in: context)
            }
            try self.pruneSavedQuotes(ids, in: context)
            try self.markCatalogErased(ids, in: context)
            return ids
        }
        if !ids.isEmpty {
            NotificationCenter.default.post(name: .translationCacheUpdated, object: nil)
            self.notifyLibraryChange()
        }
        return ids.count
    }
}

private extension SwiftDataQuoteRepository {
    func markCatalogErased(_ ids: Set<UUID>, in context: ModelContext) throws {
        guard !ids.isEmpty else { return }
        let aliases = try context.fetch(FetchDescriptor<Quote>(predicate: #Predicate { $0.catalogAlias != nil }))
        for alias in aliases where alias.catalogAlias.map(ids.contains) == true {
            try SwiftDataTranslationRepository.stageDeletion(for: alias.id, in: context)
            context.delete(alias)
        }
        for receipt in try context.fetch(FetchDescriptor<QuoteSeedReceipt>()) {
            if let id = receipt.quoteID, ids.contains(id) {
                receipt.quoteID = nil
            }
        }
    }

    private func pruneSavedQuotes(_ ids: Set<UUID>, in context: ModelContext) throws {
        guard !ids.isEmpty else { return }
        for preferences in try context.fetch(FetchDescriptor<UserPreferences>()) {
            preferences.savedQuoteIDs.subtract(ids)
        }
    }

    private func notifyTranslationChange(for id: UUID) {
        NotificationCenter.default.post(name: .translationCacheUpdated, object: nil, userInfo: ["quoteID": id])
    }

    private func fetchQuote(id: UUID, in context: ModelContext) throws -> Quote? {
        var descriptor = FetchDescriptor<Quote>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        let row = try context.fetch(descriptor).first
        guard let canonical = row?.catalogAlias else { return row }
        return try context.fetch(FetchDescriptor<Quote>(predicate: #Predicate { $0.id == canonical })).first
    }

    private func requireQuote(id: UUID, in context: ModelContext) throws -> Quote {
        guard let quote = try self.fetchQuote(id: id, in: context) else { throw QuoteRepositoryError.quoteNotFound }
        return quote
    }
}

// MARK: - Errors

enum QuoteRepositoryError: UserFacingError {
    case seedDataNotFound
    case noQuotesAvailable
    case invalidSeedData
    case quoteNotFound
    case conflictingEdit

    var errorDescription: String? {
        switch self {
        case .seedDataNotFound:
            "Could not find the bundled quote catalog."
        case .noQuotesAvailable:
            "No quotes available in the database"
        case .invalidSeedData:
            "Seed data is invalid or missing collection tags"
        case .conflictingEdit:
            "This passage changed in another window. Reopen it to see the latest version."
        case .quoteNotFound:
            "Quote not found"
        }
    }
}

// swiftlint:enable function_parameter_count

private extension SwiftDataQuoteRepository {
    func notifyLibraryChange() {
        NotificationCenter.default.post(name: .libraryDidChange, object: nil)
    }
}

private extension SwiftDataQuoteRepository {
    private func applyStoredRunic(to quote: Quote, textLatin: String, storedRunic: RunicTextBundle?) {
        quote.cirthEncodingRaw = LegacyCirthEncodingMigration.encoding
        if let storedRunic {
            quote.runicElder = storedRunic.elder
            quote.runicYounger = storedRunic.younger
            quote.runicCirth = storedRunic.cirth
            return
        }

        quote.runicElder = self.transliterator.transliterate(textLatin, to: .elder).glyphOutput
        quote.runicYounger = self.transliterator.transliterate(textLatin, to: .younger).glyphOutput
        quote.runicCirth = self.transliterator.transliterate(textLatin, to: .cirth).glyphOutput
    }

    /// Ensure a quote has transliteration for the requested script
    private func ensureTransliteration(for quote: Quote, script: RunicScript, in context: ModelContext) throws {
        var needsSave = false

        switch script {
        case .elder:
            if quote.runicElder == nil {
                quote.runicElder = self.transliterator.transliterate(quote.textLatin, to: .elder).glyphOutput
                needsSave = true
            }
        case .younger:
            if quote.runicYounger == nil {
                quote.runicYounger = self.transliterator.transliterate(quote.textLatin, to: .younger).glyphOutput
                needsSave = true
            }
        case .cirth:
            if quote.runicCirth == nil {
                quote.runicCirth = self.transliterator.transliterate(quote.textLatin, to: .cirth).glyphOutput
                quote.cirthEncodingRaw = LegacyCirthEncodingMigration.encoding
                needsSave = true
            }
        }

        if needsSave {
            try self.commit(context)
        }
    }
}
