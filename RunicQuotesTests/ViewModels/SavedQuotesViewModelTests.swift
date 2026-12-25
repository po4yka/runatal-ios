//
//  SavedQuotesViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct SavedQuotesViewModelTests {
    @Test
    func refreshKeepsOnlyBookmarkedMatchesInTheCurrentOrder() {
        let first = TestSupport.makeQuoteRecord(text: "The hidden road", author: "Tolkien")
        let second = TestSupport.makeQuoteRecord(text: "Another road", author: "Reader")
        let other = TestSupport.makeQuoteRecord(text: "Other", author: "Virgil")
        let outsideScope = TestSupport.makeQuoteRecord(text: "Outside the collection")
        let preferences = TestPreferencesRepository()
        var snapshot = UserPreferencesSnapshot()
        snapshot.savedQuoteIDs = [outsideScope.id, first.id, second.id]
        preferences.snapshotResult = .success(snapshot)
        let viewModel = SavedQuotesViewModel(preferencesRepository: preferences)
        let matches = [second, other, first]

        viewModel.refresh()

        #expect(viewModel.state.errorMessage == nil)
        #expect(viewModel.state.savedIDs == snapshot.savedQuoteIDs)
        #expect(viewModel.visibleQuotes(in: matches, savedOnly: true).map(\.id) == [second.id, first.id])
        #expect(viewModel.visibleQuotes(in: matches, savedOnly: false).map(\.id) == matches.map(\.id))
    }

    @Test
    func toggleAddsAndRemovesTheBookmarkInSwiftData() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "A saved passage", author: "Reader", source: nil, collection: .motivation)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let viewModel = SavedQuotesViewModel(preferencesRepository: preferences)

        viewModel.refresh()
        #expect(viewModel.state.savedIDs == [])
        viewModel.toggleSaved(quote.id)
        #expect(viewModel.state.savedIDs == [quote.id])
        #expect(try preferences.snapshot().savedQuoteIDs == [quote.id])
        viewModel.toggleSaved(quote.id)
        #expect(viewModel.visibleQuotes(in: [quote], savedOnly: true).isEmpty)
        #expect(try preferences.snapshot().savedQuoteIDs.isEmpty)
    }

    @Test
    func refreshPicksUpOtherScreensAndExcludesArchivedQuotesUntilRestored() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "A newly saved passage", author: "Reader", source: nil, collection: .motivation)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let viewModel = SavedQuotesViewModel(preferencesRepository: preferences)
        viewModel.refresh()
        #expect(viewModel.visibleQuotes(in: [quote], savedOnly: true).isEmpty)

        try preferences.apply([.toggleSavedQuote(quote.id)])
        viewModel.refresh()
        #expect(try viewModel.visibleQuotes(in: repository.allQuotes(), savedOnly: true).map(\.id) == [quote.id])

        let hidden = try repository.hideQuote(id: quote.id)
        #expect(viewModel.visibleQuotes(in: [hidden], savedOnly: true).isEmpty)
        #expect(try viewModel.visibleQuotes(in: repository.allQuotes(), savedOnly: true).isEmpty)
        _ = try repository.restoreQuote(id: quote.id)
        let deleted = try repository.softDeleteQuote(id: quote.id)
        #expect(viewModel.visibleQuotes(in: [deleted], savedOnly: true).isEmpty)
        #expect(viewModel.visibleQuotes(in: [deleted], savedOnly: false).isEmpty)
        _ = try repository.restoreQuote(id: quote.id)
        #expect(try viewModel.visibleQuotes(in: repository.allQuotes(), savedOnly: true).map(\.id) == [quote.id])
    }

    @Test
    func failedWriteKeepsTheLastPersistedSelectionAndCanRecover() {
        let saved = TestSupport.makeQuoteRecord()
        let preferences = TestPreferencesRepository()
        var snapshot = UserPreferencesSnapshot()
        snapshot.savedQuoteIDs = [saved.id]
        preferences.snapshotResult = .success(snapshot)
        preferences.saveResult = .failure(TestError(message: "save failed"))
        let viewModel = SavedQuotesViewModel(preferencesRepository: preferences)
        viewModel.refresh()

        viewModel.toggleSaved(saved.id)

        #expect(viewModel.state.errorMessage == "Couldn’t update the bookmark. save failed")
        #expect(viewModel.visibleQuotes(in: [saved], savedOnly: true).map(\.id) == [saved.id])
        preferences.saveResult = .success(())
        viewModel.toggleSaved(saved.id)
        #expect(viewModel.state.errorMessage == nil)
        #expect(viewModel.state.savedIDs == [])
        #expect(preferences.saveCalls.last?.savedQuoteIDs.isEmpty == true)
    }

    @Test
    func missingSnapshotDisablesChangesAndRefreshFailureRetainsKnownBookmarks() {
        let id = UUID()
        let preferences = TestPreferencesRepository()
        let viewModel = SavedQuotesViewModel(preferencesRepository: preferences)
        preferences.snapshotResult = .failure(TestError(message: "read failed"))
        viewModel.refresh()
        #expect(viewModel.state.savedIDs == nil)
        #expect(viewModel.state.errorMessage == "Couldn’t load bookmarks. read failed")

        var snapshot = UserPreferencesSnapshot()
        snapshot.savedQuoteIDs = [id]
        preferences.snapshotResult = .success(snapshot)
        viewModel.toggleSaved(id)
        #expect(preferences.saveCalls.isEmpty)
        viewModel.refresh()
        #expect(viewModel.state.savedIDs == [id])
        #expect(viewModel.state.errorMessage == nil)

        preferences.snapshotResult = .failure(TestError(message: "read failed"))
        viewModel.refresh()
        #expect(viewModel.state.savedIDs == [id])
        #expect(viewModel.state.errorMessage == "Couldn’t load bookmarks. read failed")
    }

    @Test
    func copyQuoteTextFormatsForSharing() {
        let quote = TestSupport.makeQuoteRecord(text: "Fortune favors the bold", author: "Virgil")
        #expect(SavedQuotesViewModel.copyQuoteText(quote) == "\"Fortune favors the bold\" -- Virgil")
    }
}
