//
//  ArchiveViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct ArchiveViewModelTests {
    @Test
    func onAppearLoadsArchivedQuotesAndComputesCounts() async throws {
        let hidden = TestSupport.makeQuoteRecord(text: "Hidden", author: "Virgil", isHidden: true)
        let deleted = TestSupport.makeQuoteRecord(text: "Deleted", author: "Tolkien", isDeleted: true, deletedAt: .now)

        let repository = TestQuoteRepository()
        repository.archivedQuotesValue = [hidden, deleted]
        let viewModel = try ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))

        viewModel.onAppear()

        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.hasArchivedQuotes)
        #expect(viewModel.filteredQuotes.count == 2)
        #expect(viewModel.countLabel == "2 archived items")

        viewModel.updateFilter(.hidden)
        #expect(viewModel.filteredQuotes.map(\.id) == [hidden.id])
        #expect(viewModel.countLabel == "1 hidden quote")

        viewModel.updateFilter(.deleted)
        #expect(viewModel.filteredQuotes.map(\.id) == [deleted.id])
        #expect(viewModel.countLabel == "1 deleted quote")
    }

    @Test
    func successfulRestoreRemovesArchiveRowAndPreservesPersistedQuoteID() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Restored passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        _ = try repository.softDeleteQuote(id: quote.id, deletedAt: Date())
        let viewModel = ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.archivedQuotes.map(\.id) == [quote.id])
        #expect(await viewModel.restoreQuote(quote.id))
        #expect(viewModel.state.archivedQuotes.isEmpty)
        let restored = try #require(try repository.quote(id: quote.id))
        #expect(!restored.isDeleted)
        #expect(!restored.isHidden)
        #expect(restored.textLatin == quote.textLatin)
    }

    @Test
    func successfulUnhideRemovesArchiveRowAndRestoresVisibility() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Hidden passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        _ = try repository.hideQuote(id: quote.id)
        let viewModel = ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(await viewModel.unhideQuote(quote.id))
        #expect(viewModel.state.archivedQuotes.isEmpty)
        #expect(try repository.allQuotes().map(\.id) == [quote.id])
    }

    @Test
    func successfulEraseRemovesArchiveRowAndPersistedQuote() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Erased passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        _ = try repository.softDeleteQuote(id: quote.id, deletedAt: Date())
        let viewModel = ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        let pending = try #require(viewModel.state.archivedQuotes.first)
        #expect(await viewModel.eraseQuote(pending))
        #expect(viewModel.state.archivedQuotes.isEmpty)
        #expect(try repository.quote(id: quote.id) == nil)
    }

    @Test
    func failedRestoreReturnsFalseKeepsArchivedRecordAndShowsError() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Archived passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        _ = try repository.softDeleteQuote(id: quote.id, deletedAt: Date())
        let provider = QuoteProvider(modelContainer: context.container, repositoryFactory: { context in
            SwiftDataQuoteRepository(modelContext: context, commit: { _ in throw CocoaError(.fileWriteUnknown) })
        })
        let viewModel = ArchiveViewModel(quoteProvider: provider)
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(await !viewModel.restoreQuote(quote.id))
        #expect(viewModel.state.archivedQuotes.map(\.id) == [quote.id])
        #expect(viewModel.state.errorMessage != nil)
        #expect(viewModel.state.pendingActionIDs.isEmpty)
        #expect(try repository.quote(id: quote.id)?.isDeleted == true)
    }
}

extension ArchiveViewModelTests {
    @Test
    func confirmationExpiresOnRestoreEvenAfterASecondDeletionAtTheSameTime() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Wolf", author: "Ada", source: nil, collection: .motivation)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        try preferences.apply([.toggleSavedQuote(quote.id)])
        let date = Date()
        let deleted = try repository.softDeleteQuote(id: quote.id, deletedAt: date)
        let archive = ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        archive.onAppear()
        try await #require(TestSupport.eventually { archive.state.archivedQuotes == [deleted] })
        _ = try repository.restoreQuote(id: quote.id)
        #expect(await !archive.eraseQuote(deleted))
        let latest = try repository.softDeleteQuote(id: quote.id, deletedAt: date)
        #expect(await !archive.eraseQuote(deleted))
        #expect(await !archive.restoreQuote(quote.id))
        #expect(throws: QuoteRepositoryError.self) { try repository.restoreQuote(id: quote.id, original: deleted) }
        #expect(try repository.quote(id: quote.id) == latest)
        #expect(try preferences.snapshot().isQuoteSaved(quote.id))
        _ = try repository.restoreQuote(id: quote.id)
        _ = try repository.updateQuote(id: quote.id, textLatin: "Restored and edited", author: "Ada", source: nil, collection: .stoic)
        archive.onAppear()
        try await #require(TestSupport.eventually { !archive.state.isLoading && archive.state.archivedQuotes.isEmpty })
        #expect(await !archive.eraseQuote(deleted))
        #expect(try repository.quote(id: quote.id)?.textLatin == "Restored and edited")
    }
}

extension ArchiveViewModelTests {
    @Test
    func failedRefreshKeepsTheSelectionAndEraseCanRetryOnlyForDeletedRows() async throws {
        let hidden = TestSupport.makeQuoteRecord(isHidden: true)
        let older = TestSupport.makeQuoteRecord(isDeleted: true, deletedAt: Date(timeIntervalSince1970: 10))
        let newer = TestSupport.makeQuoteRecord(isDeleted: true, deletedAt: Date(timeIntervalSince1970: 20))
        let repository = TestQuoteRepository()
        repository.archivedQuotesValue = [hidden, newer, older]
        let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })
        let model = ArchiveViewModel(quoteProvider: provider)
        model.onAppear()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        model.updateFilter(.deleted)
        #expect(model.filteredQuotes == [older, newer])
        repository.archivedQuotesError = TestError(message: "Private detail")
        model.onAppear()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.filteredQuotes == [older, newer])
        let message = try #require(model.state.errorMessage)
        #expect(!message.contains("Private detail"))
        repository.archivedQuotesError = nil
        model.onAppear()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.errorMessage == nil)
        #expect(await !model.eraseQuote(hidden))
        #expect(await !model.restoreQuote(UUID()))
        #expect(repository.restoredQuoteIDs.isEmpty)
        #expect(repository.erasedQuoteIDs.isEmpty)
        repository.eraseError = TestError(message: "Store unavailable")
        #expect(await !model.eraseQuote(older))
        #expect(model.state.errorMessage != nil)
        #expect(model.state.pendingActionIDs.isEmpty)
        #expect(model.filteredQuotes == [older, newer])
        repository.eraseError = nil
        #expect(await model.eraseQuote(older))
        #expect(await !model.eraseQuote(older))
        #expect(model.state.errorMessage == nil)
        #expect(model.state.pendingActionIDs.isEmpty)
        #expect(model.filteredQuotes == [newer])
        #expect(repository.erasedQuoteIDs == [older.id])
    }
}

extension ArchiveViewModelTests {
    @Test
    func archiveFiltersKeepDistinctLabelsAndIdentifiers() {
        #expect(ArchiveFilter.allCases.map(\.id) == ["all", "hidden", "deleted"])
        #expect(ArchiveFilter.allCases.map(\.displayName) == ["All", "Hidden", "Deleted"])
    }
}
