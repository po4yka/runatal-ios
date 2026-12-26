//
//  TestDoubles.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes

struct TestError: Error, Equatable, LocalizedError {
    let message: String

    var errorDescription: String? {
        self.message
    }
}

struct CachedTranslationCall {
    let result: TranslationResult
    let quoteID: UUID
    let sourceText: String
}

final class TestPreferencesRepository: UserPreferencesRepository, @unchecked Sendable {
    private let lock = NSLock()

    var snapshotResult: Result<UserPreferencesSnapshot, Error> = .success(UserPreferencesSnapshot())
    var saveResult: Result<Void, Error> = .success(())

    private(set) var saveCalls: [UserPreferencesSnapshot] = []

    func snapshot() throws -> UserPreferencesSnapshot {
        switch self.snapshotResult {
        case .success(let snapshot):
            snapshot
        case .failure(let error):
            throw error
        }
    }

    func apply(_ mutations: [UserPreferencesMutation]) throws -> UserPreferencesSnapshot {
        var snapshot = try self.snapshot()
        for mutation in mutations {
            try mutation.apply(to: &snapshot)
        }
        self.lock.withLock {
            self.saveCalls.append(snapshot)
        }

        switch self.saveResult {
        case .success:
            self.snapshotResult = .success(snapshot)
            return snapshot
        case .failure(let error):
            throw error
        }
    }
}

final class TestTranslationRepository: TranslationRepository, @unchecked Sendable {
    private let lock = NSLock()

    var latestTranslationResults: [UUID: [RunicScript: TranslationResult]] = [:]
    var latestTranslationError: Error?
    var cacheError: Error?
    var deleteError: Error?
    var backfillError: Error?

    private(set) var cacheCalls: [CachedTranslationCall] = []
    private(set) var deleteCalls: [UUID] = []
    private(set) var backfillCallCount = 0

    func latestTranslation(for quoteID: UUID, script: RunicScript) throws -> TranslationResult? {
        if let latestTranslationError {
            throw latestTranslationError
        }
        return self.lock.withLock {
            self.latestTranslationResults[quoteID]?[script]
        }
    }

    func latestTranslations(for quoteIDs: [UUID], script: RunicScript) throws -> [UUID: TranslationResult] {
        if let latestTranslationError {
            throw latestTranslationError
        }
        return self.lock.withLock {
            Dictionary(uniqueKeysWithValues: quoteIDs.compactMap { id in
                self.latestTranslationResults[id]?[script].map { (id, $0) }
            })
        }
    }

    func cache(result: TranslationResult, for quoteID: UUID, sourceText: String) throws {
        if let cacheError {
            throw cacheError
        }

        self.lock.withLock {
            self.cacheCalls.append(
                CachedTranslationCall(
                    result: result,
                    quoteID: quoteID,
                    sourceText: sourceText,
                ),
            )
            var existing = self.latestTranslationResults[quoteID] ?? [:]
            existing[result.script] = result
            self.latestTranslationResults[quoteID] = existing
        }
    }

    func cache(results: [TranslationResult], for quoteID: UUID, sourceText: String) throws {
        try results.forEach { try self.cache(result: $0, for: quoteID, sourceText: sourceText) }
    }

    func deleteTranslations(for quoteID: UUID) throws {
        if let deleteError {
            throw deleteError
        }

        self.lock.withLock {
            self.deleteCalls.append(quoteID)
            self.latestTranslationResults[quoteID] = nil
        }
    }

    func backfillAllQuotes() async throws {
        if let backfillError {
            throw backfillError
        }

        self.lock.withLock {
            self.backfillCallCount += 1
        }
    }
}

final class TestQuoteRepository: QuoteRepository, @unchecked Sendable {
    private let lock = NSLock()

    var seedError: Error?
    var quoteOfTheDayError: Error?
    var randomQuoteError: Error?
    var allQuotesError: Error?
    var archivedQuotesError: Error?
    var quoteError: Error?
    var createError: Error?
    var updateError: Error?
    var hideError: Error?
    var softDeleteError: Error?
    var restoreError: Error?
    var eraseError: Error?
    var purgeError: Error?

    var quoteOfTheDayQuote = TestSupport.makeQuoteRecord()
    var randomQuoteQueue = [TestSupport.makeQuoteRecord()]
    var allQuotesValue = [QuoteRecord]()
    var archivedQuotesValue = [QuoteRecord]()
    var quoteByID = [UUID: QuoteRecord]()
    var purgeDeletedQuotesValue = 0

    private(set) var seedCallCount = 0
    private(set) var quoteOfTheDayScripts: [RunicScript] = []
    private(set) var randomQuoteScripts: [RunicScript] = []
    private(set) var quoteByIDCallCount = 0
    private(set) var allQuotesCallCount = 0
    private(set) var archivedQuotesCallCount = 0
    private(set) var createdQuotes: [QuoteRecord] = []
    private(set) var updatedQuotes: [QuoteRecord] = []
    private(set) var hiddenQuoteIDs: [UUID] = []
    private(set) var softDeletedQuoteIDs: [UUID] = []
    private(set) var restoredQuoteIDs: [UUID] = []
    private(set) var erasedQuoteIDs: [UUID] = []
    private(set) var purgeCutoffDates: [Date] = []

    func seedIfNeeded() throws {
        if let seedError {
            throw seedError
        }
        self.lock.withLock {
            self.seedCallCount += 1
        }
    }

    func quoteOfTheDay(for script: RunicScript) throws -> QuoteRecord {
        if let quoteOfTheDayError {
            throw quoteOfTheDayError
        }

        return self.lock.withLock {
            self.quoteOfTheDayScripts.append(script)
            return self.quoteOfTheDayQuote
        }
    }

    func randomQuote(for script: RunicScript) throws -> QuoteRecord {
        if let randomQuoteError {
            throw randomQuoteError
        }

        return self.lock.withLock {
            self.randomQuoteScripts.append(script)
            if !self.randomQuoteQueue.isEmpty {
                return self.randomQuoteQueue.removeFirst()
            }
            return self.quoteOfTheDayQuote
        }
    }

    func libraryQuotes() throws -> [LibraryQuote] {
        try self.allQuotes().compactMap(LibraryQuote.init(from:))
    }

    func allQuotes() throws -> [QuoteRecord] {
        if let allQuotesError {
            throw allQuotesError
        }

        return self.lock.withLock {
            self.allQuotesCallCount += 1
            return self.allQuotesValue
        }
    }

    func quote(id: UUID) throws -> QuoteRecord? {
        if let quoteError {
            throw quoteError
        }
        return self.lock.withLock {
            self.quoteByIDCallCount += 1
            return self.quoteByID[id]
        }
    }

    func readingLibraryQuotes() throws -> [QuoteRecord] {
        if let allQuotesError {
            throw allQuotesError
        }
        return self.lock.withLock { Array(self.quoteByID.values) }
    }

    func archivedQuotes() throws -> [QuoteRecord] {
        if let archivedQuotesError {
            throw archivedQuotesError
        }

        return self.lock.withLock {
            self.archivedQuotesCallCount += 1
            return self.archivedQuotesValue
        }
    }

    func createQuote(
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle?,
        translations: [TranslationResult] = [],
    ) throws -> QuoteRecord {
        if let createError {
            throw createError
        }

        let record = TestSupport.makeQuoteRecord(
            text: textLatin,
            author: author,
            source: source,
            collection: collection,
            runicElder: storedRunic?.elder,
            runicYounger: storedRunic?.younger,
            runicCirth: storedRunic?.cirth,
            isUserGenerated: true,
        )

        return self.lock.withLock {
            self.createdQuotes.append(record)
            self.quoteByID[record.id] = record
            return record
        }
    }

    // swiftlint:disable:next function_parameter_count
    func updateQuote(
        id: UUID,
        original: QuoteRecord? = nil,
        textLatin: String,
        author: String,
        source: String?,
        collection: QuoteCollection,
        storedRunic: RunicTextBundle?,
    ) throws -> QuoteRecord {
        if let updateError {
            throw updateError
        }

        let record = TestSupport.makeQuoteRecord(
            id: id,
            text: textLatin,
            author: author,
            source: source,
            collection: collection,
            runicElder: storedRunic?.elder,
            runicYounger: storedRunic?.younger,
            runicCirth: storedRunic?.cirth,
            isUserGenerated: true,
        )

        return self.lock.withLock {
            self.updatedQuotes.append(record)
            self.quoteByID[id] = record
            return record
        }
    }

    func moveQuote(id: UUID, to collection: QuoteCollection) throws -> QuoteRecord {
        guard let quote = try self.quote(id: id) else { throw QuoteRepositoryError.quoteNotFound }
        return try self.updateQuote(id: id, textLatin: quote.textLatin, author: quote.author, source: quote.source, collection: collection, storedRunic: nil)
    }

    func hideQuote(id: UUID) throws -> QuoteRecord {
        if let hideError {
            throw hideError
        }

        return self.lock.withLock {
            self.hiddenQuoteIDs.append(id)
            let existing = self.quoteByID[id] ?? TestSupport.makeQuoteRecord(id: id)
            let record = TestSupport.makeQuoteRecord(
                id: existing.id,
                text: existing.textLatin,
                author: existing.author,
                source: existing.source,
                collection: existing.collection,
                runicElder: existing.runicElder,
                runicYounger: existing.runicYounger,
                runicCirth: existing.runicCirth,
                createdAt: existing.createdAt,
                isHidden: true,
                isDeleted: false,
                deletedAt: nil,
                isUserGenerated: existing.isUserGenerated,
            )
            self.quoteByID[id] = record
            return record
        }
    }

    func softDeleteQuote(id: UUID, deletedAt: Date) throws -> QuoteRecord {
        if let softDeleteError {
            throw softDeleteError
        }

        return self.lock.withLock {
            self.softDeletedQuoteIDs.append(id)
            let existing = self.quoteByID[id] ?? TestSupport.makeQuoteRecord(id: id)
            let record = TestSupport.makeQuoteRecord(
                id: existing.id,
                text: existing.textLatin,
                author: existing.author,
                source: existing.source,
                collection: existing.collection,
                runicElder: existing.runicElder,
                runicYounger: existing.runicYounger,
                runicCirth: existing.runicCirth,
                createdAt: existing.createdAt,
                isHidden: existing.isHidden,
                isDeleted: true,
                deletedAt: deletedAt,
                isUserGenerated: existing.isUserGenerated,
            )
            self.quoteByID[id] = record
            return record
        }
    }

    func restoreQuote(id: UUID, original: QuoteRecord? = nil) throws -> QuoteRecord {
        if let restoreError {
            throw restoreError
        }

        return try self.lock.withLock {
            self.restoredQuoteIDs.append(id)
            let existing = self.quoteByID[id] ?? TestSupport.makeQuoteRecord(id: id)
            if let original, original != existing { throw QuoteRepositoryError.conflictingEdit }
            let record = TestSupport.makeQuoteRecord(
                id: existing.id,
                text: existing.textLatin,
                author: existing.author,
                source: existing.source,
                collection: existing.collection,
                runicElder: existing.runicElder,
                runicYounger: existing.runicYounger,
                runicCirth: existing.runicCirth,
                createdAt: existing.createdAt,
                isHidden: false,
                isDeleted: false,
                deletedAt: nil,
                isUserGenerated: existing.isUserGenerated,
            )
            self.quoteByID[id] = record
            return record
        }
    }

    func eraseQuote(_ confirmed: QuoteRecord) throws {
        let id = confirmed.id
        if let eraseError {
            throw eraseError
        }

        self.lock.withLock {
            self.erasedQuoteIDs.append(id)
            self.quoteByID[id] = nil
        }
    }

    func purgeDeletedQuotes(before cutoffDate: Date) throws -> Int {
        if let purgeError {
            throw purgeError
        }

        return self.lock.withLock {
            self.purgeCutoffDates.append(cutoffDate)
            return self.purgeDeletedQuotesValue
        }
    }
}

private extension NSLock {
    func withLock<T>(_ work: () -> T) -> T {
        self.lock()
        defer { self.unlock() }
        return work()
    }
}

extension LibraryQuote {
    init?(from record: QuoteRecord) {
        guard !record.isHidden, !record.isDeleted else { return nil }
        self.init(id: record.id, textLatin: record.textLatin, author: record.author, collection: record.collection, isPersonal: record.isPersonal)
    }
}
