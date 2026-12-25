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

    /// Get all quotes
    func allQuotes() async throws -> [QuoteRecord] {
        try self.repository.allQuotes()
    }

    func readingLibraryQuotes() async throws -> [QuoteRecord] {
        try self.repository.readingLibraryQuotes()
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
    func restoreQuote(id: UUID) async throws -> QuoteRecord {
        try self.repository.restoreQuote(id: id)
    }

    /// Erase a quote permanently.
    func eraseQuote(id: UUID) async throws {
        try self.repository.eraseQuote(id: id)
    }

    /// Purge soft-deleted quotes older than a cutoff date.
    func purgeDeletedQuotes(before cutoffDate: Date) async throws -> Int {
        try self.repository.purgeDeletedQuotes(before: cutoffDate)
    }
}
