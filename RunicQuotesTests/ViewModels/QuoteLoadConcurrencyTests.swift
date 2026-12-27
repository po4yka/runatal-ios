//
//  QuoteLoadConcurrencyTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct QuoteLoadConcurrencyTests {
    @Test
    func supersededRealActorResponseCannotOverwriteCurrentScriptOrQuote() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let first = try repository.createQuote(textLatin: "First passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let second = try repository.createQuote(textLatin: "Second passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let delayed = DelayedQuoteReader(base: QuoteProvider(modelContainer: context.container))
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let model = QuoteViewModel(quoteProvider: delayed, translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
        var presentations: [PresentedQuote] = []
        let observation = model.$state.sink { state in
            if !state.isLoading {
                presentations.append(PresentedQuote(id: state.currentQuoteID, latin: state.latinText, runic: state.runicText, script: state.currentScript))
            }
        }
        model.onAppear()
        #expect(await waitForAsyncCondition { await delayed.isSuspended })
        _ = try repository.hideQuote(id: first.id)
        model.onScriptChanged(.cirth)
        model.onNextQuoteTapped()
        model.onLibraryChanged()
        #expect(await TestSupport.eventually { !model.state.isLoading && model.state.currentQuoteID == second.id })
        let expectedRunes = RunicTransliterator.transliterate(second.textLatin, to: .cirth).glyphOutput
        #expect(model.state.currentScript == .cirth)
        #expect(model.state.currentReadingMode == .random)
        #expect(model.state.runicText == expectedRunes)
        await delayed.release()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == second.id)
        #expect(model.currentQuoteRecord()?.id == second.id)
        #expect(presentations.allSatisfy { $0.id == second.id && $0.latin == second.textLatin && $0.runic == expectedRunes && $0.script == .cirth })
        withExtendedLifetime(observation) {}
    }

    @Test
    func delayedRealTranslationCannotMixStateOrUndoPendingNextAfterCacheEvent() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let first = try repository.createQuote(textLatin: "The wolf hunts at night", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let second = try repository.createQuote(textLatin: "A quiet passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let translations = DelayedTranslationReader(base: TranslationProvider(modelContainer: context.container))
        let model = QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: context.container),
            translationProvider: translations,
            preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: context),
        )
        model.onQuoteSaved(first.id)
        #expect(await TestSupport.eventually { !model.state.isLoading && model.state.currentQuoteID == first.id })
        var frames: [PresentedQuote] = []
        let observation = model.$state.sink { state in
            if !state.isLoading {
                frames.append(PresentedQuote(id: state.currentQuoteID, latin: state.latinText, runic: state.runicText, script: state.currentScript))
            }
        }
        await translations.blockNextLookup()
        model.onScriptChanged(.younger)
        #expect(await waitForAsyncCondition { await translations.isSuspended })
        _ = try repository.hideQuote(id: first.id)
        model.onNextQuoteTapped()
        model.onLibraryChanged()
        model.onTranslationCacheUpdated(for: first.id)
        #expect(await TestSupport.eventually { !model.state.isLoading && model.state.currentQuoteID == second.id })
        #expect(model.state.currentReadingMode == .random)
        let expected = RunicTransliterator.transliterate(second.textLatin, to: .younger).glyphOutput
        #expect(model.state.runicText == expected)
        await translations.release()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == second.id)
        #expect(frames.allSatisfy { frame in
            (frame.id == first.id && frame.latin == first.textLatin && frame.script == .elder)
                || (frame.id == second.id && frame.latin == second.textLatin && frame.runic == expected && frame.script == .younger)
        })
        withExtendedLifetime(observation) {}
    }

    @Test
    func movedCurrentPassageDoesNotRemainOutsideSelectedCollection() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let first = try repository.createQuote(textLatin: "Stoic passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        try preferences.apply([.collection(.stoic)])
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
        model.onAppear()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == first.id)
        _ = try repository.updateQuote(id: first.id, textLatin: first.textLatin, author: first.author, source: nil, collection: .motivation, storedRunic: nil)
        model.onLibraryChanged()
        #expect(await TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == nil)
        #expect(model.state.currentCollection == .stoic)
        #expect(model.state.runicText.isEmpty)
        #expect(model.state.errorMessage != nil)
        #expect(model.currentQuoteRecord() == nil)
        #expect(model.state.latinText.isEmpty)
        #expect(model.state.currentTranslation == nil)
        model.onCollectionChanged(.motivation)
        #expect(await TestSupport.eventually { model.state.currentQuoteID == first.id })
        #expect(model.currentQuoteRecord()?.collection == .motivation)
    }

    @Test
    func widgetScriptContextDoesNotOverwriteGlobalReadingPreferences() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let quote = try repository.createQuote(textLatin: "Read this passage", author: "Reader", source: nil, collection: .stoic, storedRunic: nil, translations: [])
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
        model.onOpenQuoteDeepLink(quoteID: quote.id, scriptRaw: RunicScript.cirth.rawValue, modeRaw: WidgetMode.random.rawValue, collectionRaw: nil)
        #expect(await TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == quote.id)
        #expect(model.state.currentScript == .cirth)
        #expect(model.state.currentFont.isCompatible(with: .cirth))
        #expect(try preferences.snapshot().selectedScript == .elder)
        #expect(try preferences.snapshot().widgetMode == .daily)
    }
}

private actor DelayedQuoteReader: QuoteReading {
    let base: QuoteProvider
    private var shouldSuspend = true
    private var continuation: CheckedContinuation<Void, Never>?
    var isSuspended: Bool {
        self.continuation != nil
    }

    init(base: QuoteProvider) {
        self.base = base
    }

    func quote(id: UUID) async throws -> QuoteRecord? {
        try await self.base.quote(id: id)
    }

    func readingQuote(in collection: QuoteCollection, mode: WidgetMode, date: Date, avoiding currentID: UUID?) async throws -> QuoteRecord? {
        let quotes = try await self.base.readingQuote(in: collection, mode: mode, date: date, avoiding: currentID)
        if self.shouldSuspend {
            self.shouldSuspend = false
            await withCheckedContinuation { self.continuation = $0 }
        }
        return quotes
    }

    func moveQuote(id: UUID, to collection: QuoteCollection) async throws -> QuoteRecord {
        try await self.base.moveQuote(id: id, to: collection)
    }

    func hideQuote(id: UUID) async throws -> QuoteRecord {
        try await self.base.hideQuote(id: id)
    }

    func softDeleteQuote(id: UUID, deletedAt: Date) async throws -> QuoteRecord {
        try await self.base.softDeleteQuote(id: id, deletedAt: deletedAt)
    }

    func release() {
        self.continuation?.resume(); self.continuation = nil
    }
}

private func waitForAsyncCondition(_ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(2)
    while clock.now < deadline {
        if await condition() {
            return true
        }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
}

private struct PresentedQuote {
    let id: UUID?
    let latin: String
    let runic: String
    let script: RunicScript
}

private actor DelayedTranslationReader: QuoteTranslationReading {
    let base: TranslationProvider
    private var shouldSuspend = false
    private var continuation: CheckedContinuation<Void, Never>?
    var isSuspended: Bool {
        self.continuation != nil
    }

    init(base: TranslationProvider) {
        self.base = base
    }

    func blockNextLookup() {
        self.shouldSuspend = true
    }

    func latestTranslation(for quoteID: UUID, script: RunicScript) async throws -> TranslationResult? {
        let result = try await self.base.latestTranslation(for: quoteID, script: script)
        if self.shouldSuspend {
            self.shouldSuspend = false
            await withCheckedContinuation { self.continuation = $0 }
        }
        return result
    }

    func release() {
        self.continuation?.resume(); self.continuation = nil
    }
}

extension QuoteLoadConcurrencyTests {
    @Test
    func nextAndNewSettingsEndTheLinkScriptWithoutWritingItToPreferences() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let quote = try #require(try repository.allQuotes().first)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
        model.onOpenQuoteDeepLink(quoteID: quote.id, scriptRaw: RunicScript.younger.rawValue, modeRaw: nil, collectionRaw: nil)
        try await #require(TestSupport.eventually { !model.state.isLoading && model.state.currentScript == .younger })
        try preferences.apply([.script(.cirth)])
        model.onPreferencesChanged()
        #expect(await TestSupport.eventually { model.state.currentScript == .cirth && !model.state.isTemporaryScript })
        model.onOpenQuoteDeepLink(quoteID: quote.id, scriptRaw: RunicScript.younger.rawValue, modeRaw: nil, collectionRaw: nil)
        try await #require(TestSupport.eventually { model.state.currentScript == .younger })
        model.onNextQuoteTapped()
        #expect(await TestSupport.eventually { model.state.currentQuoteID != quote.id && model.state.currentScript == .cirth })
        #expect(try preferences.snapshot().selectedScript == .cirth)
    }

    @Test
    func bookmarkRetryDoesNotFetchTheLibraryOrChangeAnotherPassage() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = TestQuoteRepository()
        let first = TestSupport.makeQuoteRecord(text: "One")
        let next = TestSupport.makeQuoteRecord(text: "Two")
        repository.quoteByID = [first.id: first, next.id: next]
        let preferences = TestPreferencesRepository()
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container, repositoryFactory: { _ in repository }), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: preferences)
        model.showQuote(withID: first.id)
        try await #require(TestSupport.eventually { !model.state.isLoading })
        let count = repository.quoteByIDCallCount
        #expect(count == 1)
        preferences.saveResult = .failure(TestError(message: "Disk full"))
        #expect(model.onToggleSaveTapped() == nil)
        #expect(model.canRetry && model.state.errorMessage == nil)
        preferences.saveResult = .success(())
        model.retryLastAction()
        model.onPreferencesChanged()
        #expect(model.state.isCurrentQuoteSaved)
        #expect(!model.state.isLoading && repository.quoteByIDCallCount == count)
        #expect(repository.allQuotesCallCount == 0)
        preferences.saveResult = .failure(TestError(message: "Disk full"))
        #expect(model.onToggleSaveTapped() == nil)
        model.showQuote(withID: next.id)
        try await #require(TestSupport.eventually { model.state.currentQuoteID == next.id })
        preferences.saveResult = .success(())
        model.retryLastAction()
        #expect(try preferences.snapshot().savedQuoteIDs == [first.id])
    }

    @Test
    func evidenceFailurePreservesSavedResultAndRecoversWithoutAReplacementPassage() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let result = HistoricalTranslationService().translate(text: "Wolf", script: .elder, fidelity: .strict)
        let quote = try repository.createQuote(textLatin: "Wolf", author: "Ada", source: nil, collection: .stoic, storedRunic: RunicTextBundle(elder: result.glyphOutput, younger: nil, cirth: nil), translations: [result])
        let cache = TestTranslationRepository()
        cache.latestTranslationError = TestError(message: "Unavailable")
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container, repositoryFactory: { _ in cache }), preferencesRepository: TestPreferencesRepository())
        model.showQuote(withID: quote.id)
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.evidenceUnavailable)
        #expect(model.state.runicText == result.glyphOutput)
        #expect(model.state.savedTranslationArtifact != nil)
        cache.latestTranslationError = nil
        model.onLibraryChanged()
        #expect(await TestSupport.eventually { !model.state.isLoading && !model.state.evidenceUnavailable })
        #expect(model.state.currentQuoteID == quote.id)
    }

    @Test
    func deletingLibraryDetailNeverShowsAnUnrelatedPassageAndUndoRestoresTheRecord() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let first = try #require(try repository.allQuotes().first)
        let model = QuoteViewModel(quoteProvider: QuoteProvider(modelContainer: context.container), translationProvider: TranslationProvider(modelContainer: context.container), preferencesRepository: TestPreferencesRepository())
        var frames: [UUID?] = []
        let observation = model.$state.dropFirst().sink { frames.append($0.currentQuoteID) }
        defer { observation.cancel() }
        model.onAppear(isLibraryDetail: true, initialPassageID: first.id)
        try await #require(TestSupport.eventually { model.state.currentQuoteID == first.id })
        #expect(frames == [first.id])
        await model.deleteQuote(ifCurrent: first.id)
        let deleted = try #require(model.state.archived)
        model.onLibraryChanged()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == first.id)
        #expect(deleted.id == first.id && deleted.isDeleted)
        #expect(try repository.restoreQuote(id: first.id, original: deleted) == first)
    }
}

extension QuoteLoadConcurrencyTests {
    @Test
    func moveRetryUpdatesTheSamePassageAndRetainsTheDestinationOnRefresh() async throws {
        let container = try TestSupport.makeModelContainer()
        let repository = TestQuoteRepository()
        let record = TestSupport.makeQuoteRecord(collection: .stoic)
        repository.quoteByID = [record.id: record]
        let preferences = TestPreferencesRepository()
        _ = try preferences.apply([.collection(.stoic)])
        let model = QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: container, repositoryFactory: { _ in repository }),
            translationProvider: TranslationProvider(modelContainer: container),
            preferencesRepository: preferences,
        )
        model.showQuote(withID: record.id)
        try await #require(TestSupport.eventually { model.state.currentQuoteID == record.id })
        repository.updateError = TestError(message: "Private detail")
        model.moveCurrentQuote(to: .tolkien)
        try await #require(TestSupport.eventually { model.canRetry })
        #expect(model.state.actionErrorMessage?.contains("Private detail") == false)
        #expect(model.currentQuoteRecord()?.collection == .stoic)
        #expect(repository.updatedQuotes.isEmpty)
        repository.updateError = nil
        model.retryLastAction()
        try await #require(TestSupport.eventually { model.state.currentCollection == .tolkien && !model.state.isLoading })
        #expect(model.state.actionErrorMessage == nil)
        #expect(!model.canRetry)
        #expect(repository.updatedQuotes.map(\.id) == [record.id])
        model.onLibraryChanged()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == record.id)
        #expect(model.currentQuoteRecord()?.collection == .tolkien)
        #expect(try preferences.snapshot().selectedCollection == .stoic)
    }

    @Test(arguments: [true, false])
    func failedArchiveActionsCanRetryOnceWithoutLosingThePassage(deleting: Bool) async throws {
        let container = try TestSupport.makeModelContainer()
        let repository = TestQuoteRepository()
        let record = TestSupport.makeQuoteRecord()
        repository.quoteByID = [record.id: record]
        let model = QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: container, repositoryFactory: { _ in repository }),
            translationProvider: TranslationProvider(modelContainer: container),
            preferencesRepository: TestPreferencesRepository(),
        )
        model.onAppear(isLibraryDetail: true, initialPassageID: record.id)
        try await #require(TestSupport.eventually { model.state.currentQuoteID == record.id })
        repository.hideError = TestError(message: "Private detail")
        repository.softDeleteError = TestError(message: "Private detail")
        if deleting {
            await model.deleteQuote(ifCurrent: record.id)
        } else {
            model.hideCurrentQuote()
        }
        try await #require(TestSupport.eventually { model.canRetry })
        #expect(model.state.archived == nil)
        #expect(model.state.actionErrorMessage?.contains("Private detail") == false)
        #expect(model.currentQuoteRecord() == record)
        repository.hideError = nil
        repository.softDeleteError = nil
        model.retryLastAction()
        try await #require(TestSupport.eventually { model.state.archived?.id == record.id })
        #expect(model.state.archived?.isDeleted == deleting)
        #expect(model.state.archived?.isHidden == !deleting)
        #expect(model.state.actionErrorMessage == nil)
        #expect(!model.canRetry)
        model.clearArchiveFeedback()
        model.retryLastAction()
        #expect(model.state.archived == nil)
        #expect(repository.hiddenQuoteIDs == (deleting ? [] : [record.id]))
        #expect(repository.softDeletedQuoteIDs == (deleting ? [record.id] : []))
    }

    @Test
    func normalizedWidgetParametersAreTemporaryAndReturningToDefaultsKeepsThePassage() async throws {
        let context = try TestSupport.makeModelContext()
        let quote = try SwiftDataQuoteRepository(modelContext: context).createQuote(
            textLatin: "Wolf", author: "Reader", source: nil, collection: .stoic,
        )
        let preferences = TestPreferencesRepository()
        let model = QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: context.container),
            translationProvider: TranslationProvider(modelContainer: context.container),
            preferencesRepository: preferences,
        )
        model.onOpenQuoteDeepLink(
            quoteID: quote.id, scriptRaw: " younger futhark ", modeRaw: "\nRANDOM ", collectionRaw: nil,
        )
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentScript == .younger)
        #expect(model.state.isTemporaryScript)
        #expect(model.state.currentReadingMode == .random)
        #expect(await model.preferredRunicText(for: quote) == model.state.runicText)
        model.useDefaultScript()
        try await #require(TestSupport.eventually { !model.state.isLoading })
        #expect(model.state.currentQuoteID == quote.id)
        #expect(model.state.currentScript == .elder)
        #expect(!model.state.isTemporaryScript)
        #expect(preferences.saveCalls.isEmpty)
    }
}
