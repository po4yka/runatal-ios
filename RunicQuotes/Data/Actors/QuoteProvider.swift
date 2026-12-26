//
//  QuoteProvider.swift
//  RunicQuotes
//
//  Created by Claude on 30.09.25.
//

import Foundation
import SwiftData

/// Serializes quote operations on its own SwiftData context and model executor.
@ModelActor
actor QuoteProvider {
    typealias RepositoryFactory = @Sendable (ModelContext) -> any QuoteRepository

    private var repositoryFactory: RepositoryFactory = { context in
        SwiftDataQuoteRepository(modelContext: context)
    }

    private lazy var repository: any QuoteRepository = self.repositoryFactory(self.modelContext)

    init(modelContainer: ModelContainer, repositoryFactory: @escaping RepositoryFactory) {
        let context = ModelContext(modelContainer)
        self.modelContainer = modelContainer
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        self.repositoryFactory = repositoryFactory
    }

    /// Get the quote of the day for a specific script
    func quoteOfTheDay(for script: RunicScript) async throws -> QuoteRecord {
        try self.repository.quoteOfTheDay(for: script)
    }

    /// Get a random quote for a specific script
    func randomQuote(for script: RunicScript) async throws -> QuoteRecord {
        try self.repository.randomQuote(for: script)
    }

    /// Seed the database if needed
    func seedIfNeeded() async throws {
        try self.repository.seedIfNeeded()
    }

    /// One provider serializes imports from all windows with other library edits.
    func installPack(_ id: String) throws -> Int {
        try QuotePackInstaller(modelContext: self.modelContext).install(packID: id)
    }

    /// Get all quotes
    func allQuotes() async throws -> [QuoteRecord] {
        try self.repository.allQuotes()
    }

    func libraryQuotes() throws -> [LibraryQuote] {
        try Task.checkCancellation()
        return try self.repository.libraryQuotes()
    }

    func readingLibraryQuotes() async throws -> [QuoteRecord] {
        try self.repository.readingLibraryQuotes()
    }

    func previewQuote(in collection: QuoteCollection, includesPersonal: Bool) async throws -> QuoteRecord? {
        var descriptor = QuoteQueries.descriptor(in: collection, includesPersonal: includesPersonal)
        descriptor.fetchLimit = 1
        let context = ModelContext(self.modelContainer)
        return try context.fetch(descriptor).first.map(QuoteRecord.init(from:))
    }

    /// Read only the rows needed for this snapshot or timeline, including their saved metadata.
    func widgetQuotes(in collection: QuoteCollection, includesPersonal: Bool, mode: WidgetMode, dates: [Date]) throws -> [QuoteRecord] {
        let context = ModelContext(self.modelContainer)
        var descriptor = QuoteQueries.descriptor(in: collection, includesPersonal: includesPersonal)
        let count = try context.fetchCount(descriptor)
        guard count > 0 else { throw QuoteRepositoryError.noQuotesAvailable }
        descriptor.fetchLimit = 1
        var selected: [Int: QuoteRecord] = [:]
        return try dates.map { date in
            let index = switch mode {
            case .daily: AppConstants.dailyQuoteIndex(for: date, totalQuotes: count)
            case .random: Int.random(in: 0 ..< count)
            }
            if let quote = selected[index] { return quote }
            descriptor.fetchOffset = index
            guard let quote = try context.fetch(descriptor).first else { throw QuoteRepositoryError.quoteNotFound }
            let record = QuoteRecord(from: quote)
            selected[index] = record
            return record
        }
    }

    /// Fetch one passage, keeping daily order consistent with the library.
    func readingQuote(in collection: QuoteCollection, mode: WidgetMode, date: Date, avoiding currentID: UUID?) throws -> QuoteRecord? {
        let context = ModelContext(self.modelContainer)
        var descriptor = QuoteQueries.descriptor(in: collection, includesPersonal: true)
        let count = try context.fetchCount(descriptor)
        guard count > 0 else { return nil }
        descriptor.fetchLimit = 1
        switch mode {
        case .daily:
            descriptor.fetchOffset = AppConstants.dailyQuoteIndex(for: date, totalQuotes: count)
        case .random:
            descriptor.fetchOffset = Int.random(in: 0 ..< count)
        }
        guard let first = try context.fetch(descriptor).first else { return nil }
        if mode == .random, count > 1, first.id == currentID, let offset = descriptor.fetchOffset {
            descriptor.fetchOffset = (offset + Int.random(in: 1 ..< count)) % count
            return try context.fetch(descriptor).first.map(QuoteRecord.init(from:))
        }
        return QuoteRecord(from: first)
    }

    /// Get a quote by id regardless of archive state.
    func quote(id: UUID) async throws -> QuoteRecord? {
        try self.repository.quote(id: id)
    }

    /// Get hidden and soft-deleted quotes.
    func archivedQuotes() async throws -> [QuoteRecord] {
        try self.repository.archivedQuotes()
    }

    /// Hide a quote without deleting it.
    func moveQuote(id: UUID, to collection: QuoteCollection) async throws -> QuoteRecord {
        try self.repository.moveQuote(id: id, to: collection)
    }

    func hideQuote(id: UUID) async throws -> QuoteRecord {
        try self.repository.hideQuote(id: id)
    }

    /// Soft delete a quote.
    func softDeleteQuote(id: UUID, deletedAt: Date = Date()) async throws -> QuoteRecord {
        try self.repository.softDeleteQuote(id: id, deletedAt: deletedAt)
    }

    /// Restore an archived quote.
    func restoreQuote(id: UUID, original: QuoteRecord? = nil) async throws -> QuoteRecord {
        try self.repository.restoreQuote(id: id, original: original)
    }

    /// Erase a quote permanently.
    func eraseQuote(_ confirmed: QuoteRecord) async throws {
        try self.repository.eraseQuote(confirmed)
    }

    /// Purge soft-deleted quotes older than a cutoff date.
    func purgeDeletedQuotes(before cutoffDate: Date) async throws -> Int {
        try self.repository.purgeDeletedQuotes(before: cutoffDate)
    }
}
