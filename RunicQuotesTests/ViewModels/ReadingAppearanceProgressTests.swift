//
//  ReadingAppearanceProgressTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct ReadingAppearanceProgressTests {
    @Test
    func continuousBackgroundEventsAllowTheSuspendedFirstLoadToComplete() async throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        try preferences.apply([.widgetIncludesPersonal(true)])
        let quote = try quotes.createQuote(textLatin: "Harja", author: "Reader", source: nil, collection: .stoic)
        let result = HistoricalTranslationService().translate(text: quote.textLatin, script: .elder)
        try SwiftDataTranslationRepository(modelContext: context).cache(result: result, for: quote.id, sourceText: quote.textLatin)
        let reader = SuspendedReadingLibrary(base: QuoteProvider(modelContainer: context.container))
        let model = ReadingAppearanceController(repository: preferences, quotes: reader, translations: TranslationProvider(modelContainer: context.container))
        model.showPreview(UUID())
        #expect(await self.waitForSuspension(reader))
        // Bracket publication with real writes. A busy main actor can outlast a fixed burst.
        let progress = AppearanceWriteProgress()
        let writes = Task.detached {
            var count = 0
            while true {
                let observed = await progress.didObservePresentation
                do {
                    try preferences.apply([.decorativeGlyphs(count.isMultiple(of: 2))])
                } catch {
                    if count == 0 { await reader.release() }
                    throw error
                }
                count += 1
                if count == 1 { await reader.release() }
                if observed, count >= 60 { return count }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        defer { writes.cancel() }
        #expect(await TestSupport.eventually { model.presentation(for: quote).source == .structuredTranslation })
        #expect(model.presentation(for: quote).text == "ᚺᚨᚱᛃᚨ")
        await progress.recordPresentation()
        let count = try await writes.value
        #expect(count >= 60)
    }

    @Test
    func anOldPreferenceSnapshotCannotCommitAfterScriptChangesDuringTheLookup() async throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        try preferences.apply([.widgetIncludesPersonal(true)])
        let quote = try quotes.createQuote(textLatin: "Harja", author: "Reader", source: nil, collection: .stoic)
        let reader = SuspendedReadingLibrary(base: QuoteProvider(modelContainer: context.container))
        let model = ReadingAppearanceController(repository: preferences, quotes: reader, translations: TranslationProvider(modelContainer: context.container))
        model.showPreview(UUID())
        #expect(await self.waitForSuspension(reader))
        try preferences.apply([.script(.younger)])
        await reader.release()
        #expect(await TestSupport.eventually { model.script == .younger })
        #expect(model.font.isCompatible(with: .younger))
        #expect(model.presentation(for: quote).text == RunicTransliterator.transliterate(quote.textLatin, to: .younger).glyphOutput)
    }

    private func waitForSuspension(_ reader: SuspendedReadingLibrary) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        while clock.now < deadline {
            if await reader.isSuspended {
                return true
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return await reader.isSuspended
    }
}

private actor SuspendedReadingLibrary: ReadingLibraryProviding {
    private let base: QuoteProvider
    private var firstLookup = true
    private var continuation: CheckedContinuation<Void, Never>?
    var isSuspended: Bool {
        self.continuation != nil
    }

    init(base: QuoteProvider) {
        self.base = base
    }

    func previewQuote(in collection: QuoteCollection, includesPersonal: Bool) async throws -> QuoteRecord? {
        let records = try await self.base.previewQuote(in: collection, includesPersonal: includesPersonal)
        if self.firstLookup {
            self.firstLookup = false
            await withCheckedContinuation { self.continuation = $0 }
            #expect(!Task.isCancelled, "A preference change must not cancel the suspended first lookup")
        }
        return records
    }

    func release() {
        self.continuation?.resume()
        self.continuation = nil
    }
}

private actor AppearanceWriteProgress {
    private(set) var didObservePresentation = false
    func recordPresentation() {
        self.didObservePresentation = true
    }
}
