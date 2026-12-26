//
//  QuoteProviderTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@Suite(.serialized, .tags(.actors))
struct QuoteProviderTests {
    @MainActor
    @Test
    func randomReadingSkipsTheCurrentPassageWhenAnotherIsAvailable() async throws {
        let context = try TestSupport.makeModelContext()
        let first = Quote(textLatin: "The only way out is through.", author: "Robert Frost")
        context.insert(first)
        try context.save()
        let provider = QuoteProvider(modelContainer: context.container)
        #expect(try await provider.readingQuote(in: .all, mode: .random, date: .now, avoiding: first.id)?.id == first.id)

        let second = Quote(textLatin: "Fortune favors the bold.", author: "Virgil")
        context.insert(second)
        try context.save()
        #expect(try await provider.readingQuote(in: .all, mode: .random, date: .now, avoiding: first.id)?.id == second.id)
        #expect(try await provider.readingQuote(in: .all, mode: .random, date: .now, avoiding: second.id)?.id == first.id)
    }

    @MainActor
    @Test
    func widgetPreviewUsesOnlyTheSelectedCollectionEvenWhenItIsEmpty() async throws {
        let context = try TestSupport.makeModelContext()
        let first = Quote(textLatin: "The only way out is through.", author: "Robert Frost")
        let second = Quote(textLatin: "Not all those who wander are lost.", author: "J.R.R. Tolkien", collection: .tolkien)
        first.builtInID = "builtin-0005"
        second.builtInID = "builtin-0002"
        context.insert(first)
        context.insert(second)
        try context.save()
        let provider = QuoteProvider(modelContainer: context.container)
        let example = try await provider.previewQuote(in: .all, includesPersonal: false)
        #expect(example?.id == first.id || example?.id == second.id)
        #expect(try await provider.previewQuote(in: .tolkien, includesPersonal: false)?.id == second.id)
        #expect(try await provider.previewQuote(in: .stoic, includesPersonal: false) == nil)
    }

    @MainActor
    @Test
    func widgetPreviewRespectsPersonalPassageVisibility() async throws {
        let context = try TestSupport.makeModelContext()
        let personal = Quote(textLatin: "My reading", author: "Reader", isUserGenerated: true)
        context.insert(personal)
        try context.save()
        let provider = QuoteProvider(modelContainer: context.container)
        #expect(try await provider.previewQuote(in: .all, includesPersonal: false) == nil)
        #expect(try await provider.previewQuote(in: .all, includesPersonal: true)?.id == personal.id)
        let published = Quote(textLatin: "The only way out is through.", author: "Robert Frost")
        published.builtInID = "builtin-0005"
        context.insert(published)
        try context.save()
        #expect(try await provider.previewQuote(in: .all, includesPersonal: false)?.id == published.id)
    }

    @MainActor
    @Test
    func unidentifiedLegacyEditsRequirePersonalPassageConsent() async throws {
        let context = try TestSupport.makeModelContext()
        let edited = Quote(textLatin: "My revised passage", author: "Reader")
        context.insert(edited)
        try context.save()
        let provider = QuoteProvider(modelContainer: context.container)
        #expect(try await provider.previewQuote(in: .all, includesPersonal: false) == nil)
        #expect(try await provider.previewQuote(in: .all, includesPersonal: true)?.id == edited.id)
        for mode in [WidgetMode.daily, .random] {
            await #expect(throws: QuoteRepositoryError.noQuotesAvailable) {
                try await provider.widgetQuotes(in: .all, includesPersonal: false, mode: mode, dates: [.now])
            }
            let allowed = try await provider.widgetQuotes(in: .all, includesPersonal: true, mode: mode, dates: [.now])
            #expect(allowed.map(\.id) == [edited.id])
        }
    }

    @Test
    func forwardsAllRepositoryCalls() async throws {
        let repository = TestQuoteRepository()
        let quote = TestSupport.makeQuoteRecord()
        repository.quoteOfTheDayQuote = quote
        repository.randomQuoteQueue = [quote]
        repository.allQuotesValue = [quote]
        repository.archivedQuotesValue = [quote]
        repository.quoteByID[quote.id] = quote
        repository.purgeDeletedQuotesValue = 3

        let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })

        try await provider.seedIfNeeded()
        #expect(try await provider.quoteOfTheDay(for: .elder).id == quote.id)
        #expect(try await provider.randomQuote(for: .younger).id == quote.id)
        #expect(try await provider.allQuotes().map(\.id) == [quote.id])
        #expect(try await provider.quote(id: quote.id)?.id == quote.id)
        #expect(try await provider.archivedQuotes().map(\.id) == [quote.id])
        #expect(try await provider.hideQuote(id: quote.id).isHidden)
        #expect(try await provider.softDeleteQuote(id: quote.id, deletedAt: .now).isDeleted)
        #expect(try await provider.restoreQuote(id: quote.id).id == quote.id)
        try await provider.eraseQuote(quote)
        #expect(try await provider.purgeDeletedQuotes(before: .now) == 3)

        #expect(repository.seedCallCount == 1)
        #expect(repository.quoteOfTheDayScripts == [.elder])
        #expect(repository.randomQuoteScripts == [.younger])
        #expect(repository.hiddenQuoteIDs == [quote.id])
        #expect(repository.softDeletedQuoteIDs == [quote.id])
        #expect(repository.restoredQuoteIDs == [quote.id])
        #expect(repository.erasedQuoteIDs == [quote.id])
        #expect(repository.purgeCutoffDates.count == 1)
    }

    @Test
    func propagatesRepositoryErrors() async throws {
        let repository = TestQuoteRepository()
        repository.quoteOfTheDayError = TestError(message: "quote failed")
        let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })

        var didThrow = false
        do {
            _ = try await provider.quoteOfTheDay(for: .elder)
        } catch {
            didThrow = true
            #expect((error as? TestError)?.message == "quote failed")
        }

        #expect(didThrow)
    }

    @MainActor
    @Test
    func mainContextEditsAreVisibleThroughExistingProvider() async throws {
        let container = try TestSupport.makeModelContainer()
        let uiRepository = SwiftDataQuoteRepository(modelContext: container.mainContext)
        let quote = try uiRepository.createQuote(
            textLatin: "The first reading",
            author: "Runatal",
            source: nil,
            collection: .motivation,
            storedRunic: nil,
        )
        let provider = QuoteProvider(modelContainer: container)
        #expect(try await provider.quote(id: quote.id)?.textLatin == "The first reading")

        _ = try uiRepository.updateQuote(
            id: quote.id,
            textLatin: "The revised reading",
            author: "Runatal",
            source: nil,
            collection: .stoic,
            storedRunic: nil,
        )

        let updated = try await provider.quote(id: quote.id)
        #expect(updated?.textLatin == "The revised reading")
        #expect(updated?.collection == .stoic)
    }

    @MainActor
    @Test
    func actorMutationPersistsForAnotherContext() async throws {
        let container = try TestSupport.makeModelContainer()
        let uiRepository = SwiftDataQuoteRepository(modelContext: container.mainContext)
        let quote = try uiRepository.createQuote(
            textLatin: "The hidden reading",
            author: "Runatal",
            source: nil,
            collection: .motivation,
            storedRunic: nil,
        )
        let provider = QuoteProvider(modelContainer: container)

        #expect(try await provider.hideQuote(id: quote.id).isHidden)

        let persistedRepository = SwiftDataQuoteRepository(modelContext: ModelContext(container))
        #expect(try persistedRepository.quote(id: quote.id)?.isHidden == true)
        #expect(try persistedRepository.allQuotes().isEmpty)
    }
}
