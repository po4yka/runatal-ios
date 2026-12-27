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

@MainActor
extension QuoteProviderTests {
    @Test
    func cancelledLibraryFetchDoesNotEnterTheRepositoryAndTheNextRequestCanLoad() async throws {
        let repository = TestQuoteRepository()
        let record = TestSupport.makeQuoteRecord()
        repository.allQuotesValue = [record]
        let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })
        let cancelled = Task { @MainActor in try await provider.libraryQuotes() }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(repository.allQuotesCallCount == 0)
        let rows = try await provider.libraryQuotes()
        #expect(rows.map(\.id) == [record.id])
        #expect(repository.allQuotesCallCount == 1)
    }

    @Test
    func randomReadingNeverRepeatsOrCrossesTheVisibleCollectionBoundary() async throws {
        let context = try TestSupport.makeModelContext()
        let quotes = (0 ..< 5).map { Quote(textLatin: "Passage \($0)", author: "Reader", collection: .stoic) }
        quotes[2].isHidden = true
        quotes[3].isSoftDeleted = true
        quotes[3].deletedAt = .now
        quotes[4].catalogAlias = quotes[0].id
        for quote in quotes { context.insert(quote) }
        context.insert(Quote(textLatin: "Other collection", author: "Reader", collection: .tolkien))
        try context.save()

        let provider = QuoteProvider(modelContainer: context.container)
        var current = quotes[0].id
        for _ in 0 ..< 16 {
            let expected = current == quotes[0].id ? quotes[1].id : quotes[0].id
            let next = try await provider.readingQuote(in: .stoic, mode: .random, date: .now, avoiding: current)
            #expect(next?.id == expected)
            current = expected
        }
    }

    @Test
    func dailyTimelineKeepsInputOrderAndMatchesHomeForTheSameVisibleLibrary() async throws {
        let context = try TestSupport.makeModelContext()
        for index in 0 ..< 3 {
            let quote = Quote(textLatin: "Entry \(index)", author: "Reader", collection: .stoic)
            quote.builtInID = "entry-\(index)"
            quote.createdAt = Date(timeIntervalSince1970: TimeInterval(index))
            context.insert(quote)
        }
        try context.save()
        let provider = QuoteProvider(modelContainer: context.container)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let next = start.addingTimeInterval(86400)
        let dates = [next, start, next]
        let rows = try await provider.widgetQuotes(in: .stoic, includesPersonal: false, mode: .daily, dates: dates)
        let first = try await provider.readingQuote(in: .stoic, mode: .daily, date: start, avoiding: nil)
        let second = try await provider.readingQuote(in: .stoic, mode: .daily, date: next, avoiding: nil)
        let firstID = try #require(first?.id)
        let secondID = try #require(second?.id)
        #expect(firstID != secondID)
        #expect(rows.map(\.id) == [secondID, firstID, secondID])
        let empty = try await provider.widgetQuotes(in: .stoic, includesPersonal: false, mode: .daily, dates: [])
        #expect(empty.isEmpty)
        #expect(try await provider.readingQuote(in: .tolkien, mode: .daily, date: start, avoiding: nil) == nil)
    }
}
