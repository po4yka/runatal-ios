//
//  QuotePackInstallerTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.repository))
struct QuotePackInstallerTests {
    @Test
    func catalogCountsAndPreviewsMatchSourceLocatedContent() throws {
        let packs = try QuotePack.loadCatalog()
        #expect(packs.map(\.quoteCount) == [32, 48, 24, 36, 20])
        #expect(packs.reduce(0) { $0 + $1.quoteCount } == 160)
        for pack in packs {
            #expect(pack.previewQuotes == Array(pack.quotes.prefix(4).map(\.textLatin)))
            #expect(pack.quotes.allSatisfy { $0.source?.contains("https://") == true })
        }
        let meditations = try #require(packs.first { $0.id == "meditations" })
        #expect(meditations.quotes.allSatisfy { $0.collection == .stoic })
    }

    @Test
    func installImportsRealSearchableQuotesAndPreservesUnrelatedPreferences() throws {
        let context = try TestSupport.makeModelContext()
        let preferences = UserPreferences(selectedTheme: .nordicDawn, savedQuoteIDs: [UUID()])
        let saved = preferences.savedQuoteIDs
        context.insert(preferences)
        try context.save()
        let installer = QuotePackInstaller(modelContext: context)
        #expect(try installer.install(packID: "havamal") == 32)
        let records = try SwiftDataQuoteRepository(modelContext: context).allQuotes()
        #expect(records.count == 32)
        #expect(records.contains { $0.textLatin.contains("Within the gates") })
        #expect(records.allSatisfy { !$0.isUserGenerated && $0.source != nil && $0.runicElder?.isEmpty == false })
        let snapshot = try SwiftDataUserPreferencesRepository(modelContext: context).snapshot()
        #expect(snapshot.savedQuoteIDs == saved)
        #expect(snapshot.selectedTheme == .nordicDawn)
        #expect(snapshot.installedPackIDs == ["havamal"])
    }

    @Test
    func repeatedInstallKeepsIdentitiesAndDoesNotResurrectErasedQuotes() throws {
        let context = try TestSupport.makeModelContext()
        let installer = QuotePackInstaller(modelContext: context)
        let repository = SwiftDataQuoteRepository(modelContext: context)
        try installer.install(packID: "prose-edda")
        let original = try repository.allQuotes()
        #expect(try installer.install(packID: "prose-edda") == 0)
        #expect(try Set(repository.allQuotes().map(\.id)) == Set(original.map(\.id)))
        let erased = try #require(original.first)
        try repository.eraseQuote(repository.softDeleteQuote(id: erased.id))
        #expect(try installer.install(packID: "prose-edda") == 0)
        #expect(try repository.quote(id: erased.id) == nil)
        #expect(try repository.allQuotes().count == 19)
    }

    @Test
    func failedCommitRollsBackQuotesReceiptsAndInstalledFlag() throws {
        let context = try TestSupport.makeModelContext()
        let failing = QuotePackInstaller(modelContext: context, commit: { _ in throw TestError(message: "save failed") })
        #expect(throws: TestError.self) { try failing.install(packID: "stoic-letters") }
        let persisted = ModelContext(context.container)
        #expect(try persisted.fetchCount(FetchDescriptor<Quote>()) == 0)
        #expect(try persisted.fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 0)
        #expect(try persisted.fetchCount(FetchDescriptor<UserPreferences>()) == 0)
    }

    @Test
    func legacyInstalledFlagGainsContentOnBootstrapWithoutDuplicates() throws {
        let context = try TestSupport.makeModelContext()
        let preferences = UserPreferences()
        preferences.catalogIdentityVersion = nil
        preferences.installedPackIDs = ["meditations"]
        context.insert(preferences)
        try context.save()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().count == 49)
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().count == 49)
        #expect(try repository.allQuotes().filter { $0.collection == .stoic }.count == 45)
    }

    @Test
    func twoWindowsImportThroughOneProviderWithoutLosingEitherPack() async throws {
        let context = try TestSupport.makeModelContext()
        let provider = QuoteProvider(modelContainer: context.container)
        async let first = provider.installPack("havamal")
        async let second = provider.installPack("meditations")
        let counts = try await [first, second]
        #expect(counts == [32, 48])
        let preferences = try SwiftDataUserPreferencesRepository(modelContext: context).snapshot()
        #expect(preferences.installedPackIDs == ["havamal", "meditations"])
        #expect(try await provider.allQuotes().count == 80)
    }

    @Test
    func unknownPackFailsWithoutPersistingAnything() throws {
        let context = try TestSupport.makeModelContext()
        #expect(throws: QuoteRepositoryError.self) { try QuotePackInstaller(modelContext: context).install(packID: "unknown") }
        #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<Quote>()) == 0)
    }
}

extension QuotePackInstallerTests {
    @Test
    func everyPackSharesCatalogIdentitiesButKeepsPersonalCopies() throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let installer = QuotePackInstaller(modelContext: context)
        let base = try #require(try repository.allQuotes().first { $0.builtInID == "builtin-0008" })
        let personal = try repository.createQuote(textLatin: base.textLatin, author: base.author, source: nil, collection: .stoic)
        _ = try repository.hideQuote(id: base.id)
        for pack in try QuotePack.loadCatalog() { try installer.install(packID: pack.id) }
        let records = try repository.allQuotes()
        #expect(records.count == 188)
        #expect(records.filter { $0.textLatin == base.textLatin }.map(\.id) == [personal.id])
        let receipts = try ModelContext(context.container).fetch(FetchDescriptor<QuoteSeedReceipt>())
        #expect(receipts.filter { $0.quoteID == base.id }.count == 2)
        let deleted = try repository.softDeleteQuote(id: base.id)
        try repository.eraseQuote(deleted)
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().filter { $0.textLatin == base.textLatin }.map(\.id) == [personal.id])
    }

    @Test
    func existingPackBookmarkAndLinkResolveToTheSharedPassage() throws {
        let context = try TestSupport.makeModelContext()
        let installer = QuotePackInstaller(modelContext: context)
        try installer.install(packID: "havamal")
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let old = try #require(try repository.allQuotes().first { $0.builtInID?.hasSuffix("stanza-007") == true })
        let settings = SwiftDataUserPreferencesRepository(modelContext: context)
        try settings.apply([.toggleSavedQuote(old.id)])
        try repository.seedIfNeeded()
        let shared = try #require(try repository.quote(id: old.id))
        #expect(shared.builtInID == "builtin-0008")
        #expect(try settings.snapshot().savedQuoteIDs == [shared.id])
        #expect(try repository.allQuotes().filter { $0.textLatin == old.textLatin }.count == 1)
    }
}

extension QuotePackInstallerTests {
    @Test
    func erasingSharedPassageRemovesLegacyAliasAndItsTranslationCache() throws {
        let context = try TestSupport.makeModelContext()
        try QuotePackInstaller(modelContext: context).install(packID: "havamal")
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let old = try #require(repository.allQuotes().first { $0.builtInID?.hasSuffix("stanza-007") == true })
        try repository.seedIfNeeded()
        let shared = try #require(try repository.quote(id: old.id))
        #expect(shared.id != old.id)
        let cache = SwiftDataTranslationRepository(modelContext: context)
        let result = TestSupport.makeTranslationResult(sourceText: old.textLatin)
        try cache.cache(result: result, for: old.id, sourceText: old.textLatin)
        let before = ModelContext(context.container)
        #expect(try before.fetch(FetchDescriptor<TranslationRecord>()).contains { $0.quoteID == old.id })
        try repository.eraseQuote(repository.softDeleteQuote(id: shared.id))
        let after = ModelContext(context.container)
        #expect(try !after.fetch(FetchDescriptor<TranslationRecord>()).contains { $0.quoteID == old.id })
        #expect(try !after.fetch(FetchDescriptor<Quote>()).contains { $0.id == old.id || $0.id == shared.id })
        #expect(try repository.quote(id: old.id) == nil)
    }
}
