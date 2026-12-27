//
//  ReaderRecoveryTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    @testable import RunicQuotes
    import SwiftData
    import SwiftUI
    import Testing

    @MainActor
    @Suite(.serialized, .tags(.viewModel))
    struct ReaderRecoveryTests {
        private func reader(_ model: QuoteViewModel, passageID: UUID? = nil) async -> CoverageHost {
            let builder = CreateEditQuoteViewBuilder { mode, onSaved in
                CreateEditQuoteView(viewModel: .preview(mode: mode), mode: mode, onSaved: onSaved)
            }
            return await CoverageHost(NavigationStack {
                QuoteView(viewModel: model, passageID: passageID, createEditQuoteViewBuilder: builder)
            }.environmentObject(FeatureDiscoveryController()).environmentObject(QuoteNavigationCoordinator()))
        }

        @Test(arguments: [false, true])
        func retryKeepsTheRequestedDestination(detail: Bool) async throws {
            let container = try TestSupport.makeModelContainer()
            let repository = SwiftDataQuoteRepository(modelContext: container.mainContext)
            let record = Quote(textLatin: "Lost in a book", author: "Reader", collection: .stoic, isUserGenerated: true)
            let model = QuoteViewModel(
                quoteProvider: QuoteProvider(modelContainer: container),
                translationProvider: TranslationProvider(modelContainer: container), preferencesRepository: TestPreferencesRepository(),
            )
            let host = await self.reader(model, passageID: detail ? record.id : nil)
            defer { host.close() }
            try #require(await host.shows("Try again"))
            #expect(model.state.currentQuoteID == nil)
            container.mainContext.insert(record)
            try container.mainContext.save()
            #expect(try repository.quote(id: record.id)?.textLatin == record.textLatin)
            try #require(host.tap("Try again"))
            #expect(await TestSupport.eventually { model.state.currentQuoteID == record.id && !model.state.isLoading })
            #expect(model.isLibraryDetail == detail)
            #expect(model.state.errorMessage == nil)
        }

        @Test
        func emptyCollectionCanBeResetWithoutLosingTheOnlyPassage() async throws {
            let context = try TestSupport.makeModelContext()
            let repository = SwiftDataQuoteRepository(modelContext: context)
            let quote = try repository.createQuote(textLatin: "Wolf", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
            let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
            try preferences.apply([.collection(.tolkien)])
            let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
            let host = await self.reader(model)
            defer { host.close() }
            try #require(await host.shows("Read all collections"))
            try #require(host.tap("Read all collections"))
            #expect(await TestSupport.eventually { model.state.currentQuoteID == quote.id })
            #expect(try preferences.snapshot().selectedCollection == .all)
        }

        @Test
        func evidenceCanRecoverWhileThePassageRemainsOpen() async throws {
            let context = try TestSupport.makeModelContext()
            let repository = SwiftDataQuoteRepository(modelContext: context)
            let quote = try repository.createQuote(textLatin: "Wolf", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
            let cache = TestTranslationRepository()
            cache.latestTranslationError = TestError(message: "Unavailable")
            let model = QuoteViewModel(
                quoteProvider: QuoteProvider(modelContainer: context.container),
                translationProvider: TranslationProvider(modelContainer: context.container, repositoryFactory: { _ in cache }),
                preferencesRepository: TestPreferencesRepository(),
            )
            let host = await self.reader(model, passageID: quote.id)
            defer { host.close() }
            try #require(await TestSupport.eventually { model.state.evidenceUnavailable && !model.state.isLoading })
            let before = try #require(host.image()?.pngData())
            cache.latestTranslationError = nil
            model.onLibraryChanged()
            try #require(await TestSupport.eventually { !model.state.evidenceUnavailable && !model.state.isLoading })
            #expect(model.state.currentQuoteID == quote.id)
            let after = try #require(host.image()?.pngData())
            #expect(before != after)
        }

        @Test
        func rejectedBookmarkShowsRecoveryAndDoesNotReportSuccess() async throws {
            let container = try TestSupport.makeModelContainer()
            let repository = SwiftDataQuoteRepository(modelContext: container.mainContext)
            let quote = try repository.createQuote(textLatin: "Wolf", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
            let preferences = TestPreferencesRepository()
            preferences.saveResult = .failure(TestError(message: "Private text"))
            let model = QuoteViewModel(
                quoteProvider: QuoteProvider(modelContainer: container),
                translationProvider: TranslationProvider(modelContainer: container), preferencesRepository: preferences,
            )
            let host = await self.reader(model)
            defer { host.close() }
            try #require(await TestSupport.eventually { model.state.currentQuoteID == quote.id })
            NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
            #expect(model.onToggleSaveTapped() == nil)
            #expect(await TestSupport.eventually { host.alert?.title == "Could not save changes" })
            #expect(host.alert?.message?.contains("Private text") == false)
            #expect(!model.state.isCurrentQuoteSaved)
        }
    }
#endif
