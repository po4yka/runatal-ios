//
//  SearchViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Combine
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct SearchViewModelTests {
    @Test
    func queryAndMatchingResultsPublishTogether() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let match = try repository.createQuote(textLatin: "Quiet", author: "Reader", source: nil, collection: .stoic)
        _ = try repository.createQuote(textLatin: "Another", author: "Reader", source: nil, collection: .tolkien)
        let model = SearchViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        model.onAppear()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        var updates: [SearchViewModel.State] = []
        let observer = model.$state.dropFirst().sink { updates.append($0) }
        defer { observer.cancel() }

        model.updateSearchText("quiet")
        model.updateSearchText("quiet")
        #expect(await TestSupport.eventually { model.state.searchText == "quiet" })
        #expect(updates.count == 1)
        let result = try #require(updates.first)
        #expect(result.searchText == "quiet")
        #expect(result.isSearchActive)
        #expect(result.filteredQuotes.map(\.id) == [match.id])
    }

    @Test
    func onAppearLoadsQuotesAndFiltersBySearchText() async throws {
        let repository = TestQuoteRepository()
        repository.allQuotesValue = [
            TestSupport.makeQuoteRecord(text: "Fortune favors the bold", author: "Virgil", collection: .stoic),
            TestSupport.makeQuoteRecord(text: "The hidden road", author: "Tolkien", collection: .tolkien),
        ]
        let viewModel = try SearchViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))

        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.errorMessage == nil)

        viewModel.updateSearchText("fortune")
        #expect(await TestSupport.eventually { viewModel.state.searchText == "fortune" })

        #expect(viewModel.state.isSearchActive)
        #expect(viewModel.state.filteredQuotes.count == 1)
        #expect(viewModel.state.filteredQuotes.first?.author == "Virgil")
    }

    @Test
    func emptyAndWhitespaceQueriesRestoreTheLibraryAndClearCollectionScope() async throws {
        let repository = TestQuoteRepository()
        let first = TestSupport.makeQuoteRecord(text: "Morning light", collection: .stoic)
        let second = TestSupport.makeQuoteRecord(text: "Another morning", collection: .motivation)
        repository.allQuotesValue = [first, second]
        let viewModel = try SearchViewModel(
            quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }),
        )
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.filteredQuotes.map(\.id) == [first.id, second.id])

        viewModel.updateSearchText(" morning ")
        viewModel.updateSelectedCollection(.stoic)
        #expect(await TestSupport.eventually { viewModel.state.selectedCollection == .stoic })
        #expect(viewModel.state.filteredQuotes.map(\.id) == [first.id])

        viewModel.updateSearchText(" \n ")
        #expect(!viewModel.state.isSearchActive)
        #expect(viewModel.state.selectedCollection == nil)
        #expect(viewModel.state.filteredQuotes.map(\.id) == [first.id, second.id])

        viewModel.updateSearchText("missing")
        #expect(await TestSupport.eventually { viewModel.state.searchText == "missing" })
        #expect(viewModel.state.filteredQuotes.isEmpty)
        viewModel.clearSearch()
        #expect(viewModel.state.filteredQuotes.map(\.id) == [first.id, second.id])
    }

    @Test
    func retryKeepsQueryAndCollectionAfterFailedLoad() async throws {
        let repository = TestQuoteRepository()
        repository.allQuotesError = TestError(message: "Unable to read quotes")
        let viewModel = try SearchViewModel(
            quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }),
        )
        viewModel.updateSearchText("road")
        viewModel.updateSelectedCollection(.tolkien)
        viewModel.onAppear()
        #expect(await TestSupport.eventually { viewModel.state.errorMessage != nil })

        let match = TestSupport.makeQuoteRecord(text: "The road", collection: .tolkien)
        repository.allQuotesError = nil
        repository.allQuotesValue = [
            match,
            TestSupport.makeQuoteRecord(text: "The road", collection: .motivation),
            TestSupport.makeQuoteRecord(text: "The hill", collection: .tolkien),
        ]
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.errorMessage == nil)
        #expect(viewModel.state.searchText == "road")
        #expect(viewModel.state.selectedCollection == .tolkien)
        #expect(viewModel.state.filteredQuotes.map(\.id) == [match.id])
    }

    @Test
    func reappearanceRefreshesCreatedEditedAndDeletedSearchResults() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let first = try repository.createQuote(textLatin: "A quiet source", author: "Reader", source: nil, collection: .motivation)
        let viewModel = SearchViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        viewModel.updateSearchText("source")
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.filteredQuotes.map(\.id) == [first.id])
        let second = try repository.createQuote(textLatin: "Another source", author: "Reader", source: nil, collection: .motivation)
        _ = try repository.updateQuote(id: first.id, textLatin: "A changed passage", author: "Reader", source: nil, collection: .motivation)
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.filteredQuotes.map(\.id) == [second.id])
        _ = try repository.softDeleteQuote(id: second.id)
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.filteredQuotes.isEmpty)
    }

    @Test
    func selectedCollectionFiltersAndToggleClearsSelection() async throws {
        let repository = TestQuoteRepository()
        repository.allQuotesValue = [
            TestSupport.makeQuoteRecord(text: "Fortune favors the bold", author: "Virgil", collection: .stoic),
            TestSupport.makeQuoteRecord(text: "The hidden road", author: "Tolkien", collection: .tolkien),
        ]
        let viewModel = try SearchViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))

        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        viewModel.updateSearchText("the")
        viewModel.updateSelectedCollection(.tolkien)
        #expect(await TestSupport.eventually { viewModel.state.selectedCollection == .tolkien })

        #expect(viewModel.state.selectedCollection == .tolkien)
        #expect(viewModel.state.filteredQuotes.count == 1)
        #expect(viewModel.state.filteredQuotes.first?.collection == .tolkien)

        viewModel.updateSelectedCollection(.tolkien)
        #expect(await TestSupport.eventually { viewModel.state.selectedCollection == nil })

        #expect(viewModel.state.selectedCollection == nil)
    }

    @Test
    func supersededSearchPublishesOnlyTheLatestAuthorAndCollection() async throws {
        let repository = TestQuoteRepository()
        let match = TestSupport.makeQuoteRecord(text: "The sea", author: "Søren", collection: .stoic)
        repository.allQuotesValue = [
            TestSupport.makeQuoteRecord(text: "The road", author: "Søren", collection: .tolkien),
            match,
        ]
        let model = try SearchViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))
        model.onAppear()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        var published: [String] = []
        let observer = model.$state.dropFirst().sink { published.append($0.searchText) }
        defer { observer.cancel() }
        model.updateSearchText("road")
        model.updateSelectedCollection(.stoic)
        model.updateSearchText("Søren")
        #expect(await TestSupport.eventually { model.state.searchText == "Søren" })
        #expect(published == ["Søren"])
        #expect(model.state.filteredQuotes.map(\.id) == [match.id])
    }

    @Test
    func clearSearchResetsPresentationState() throws {
        let repository = TestQuoteRepository()
        repository.allQuotesValue = [TestSupport.makeQuoteRecord()]
        let viewModel = try SearchViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))

        viewModel.updateSearchText("wolf")
        viewModel.updateSelectedCollection(.stoic)
        viewModel.clearSearch()

        #expect(viewModel.state.searchText.isEmpty)
        #expect(viewModel.state.selectedCollection == nil)
        #expect(!viewModel.state.isSearchActive)
        #expect(viewModel.state.filteredQuotes.isEmpty)
    }

    @Test
    func onAppearSurfacesLoadingErrors() async throws {
        let repository = TestQuoteRepository()
        repository.allQuotesError = TestError(message: "load failed")
        let viewModel = try SearchViewModel(quoteProvider: QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository }))

        viewModel.onAppear()

        #expect(await TestSupport.eventually {
            !viewModel.state.isLoading && viewModel.state.errorMessage != nil
        })
        #expect(viewModel.state.errorMessage == "The operation could not be completed. Please try again.")
    }
}

extension SearchViewModelTests {
    @Test
    func reopeningAfterCancelledSearchFindsOnlyOneCopyOfAnInstalledPack() async throws {
        let context = try TestSupport.makeModelContext()
        let model = SearchViewModel(quoteProvider: QuoteProvider(modelContainer: context.container))
        let pack = try #require(QuotePack.loadCatalog().first { $0.id == "havamal" })
        let passage = try #require(pack.quotes.first)
        model.onAppear()
        model.updateSearchText(passage.textLatin)
        model.updateSelectedCollection(passage.collection)
        model.onDisappear()
        await #expect(throws: QuoteRepositoryError.self) { try await model.installPack("unknown") }
        let imported = try await model.installPack(pack.id)
        #expect(imported == pack.quoteCount)
        #expect(try await model.installPack(pack.id) == 0)
        model.onAppear()
        defer { model.onDisappear() }
        try await #require(TestSupport.eventually { !model.state.isLoading && model.state.isSearchActive })
        #expect(model.state.selectedCollection == passage.collection)
        #expect(model.state.searchText == passage.textLatin)
        #expect(model.state.filteredQuotes.filter { $0.textLatin == passage.textLatin }.count == 1)
        #expect(model.state.errorMessage == nil)
    }
}
