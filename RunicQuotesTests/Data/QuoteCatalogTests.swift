//
//  QuoteCatalogTests.swift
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
struct QuoteCatalogTests {
    @Test
    func seededIdentityMatchesAcrossStoresAndEraseDoesNotResurrectLibrary() throws {
        let firstContext = try TestSupport.makeModelContext()
        let first = SwiftDataQuoteRepository(modelContext: firstContext)
        let second = try SwiftDataQuoteRepository(modelContext: TestSupport.makeModelContext())
        try first.seedIfNeeded()
        try second.seedIfNeeded()
        let original = try first.allQuotes()
        #expect(try Set(original.map(\.id)) == Set(second.allQuotes().map(\.id)))
        for quote in original {
            try first.eraseQuote(first.softDeleteQuote(id: quote.id))
        }
        try first.seedIfNeeded()
        #expect(try first.allQuotes().isEmpty)
        #expect(try ModelContext(firstContext.container).fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == original.count)
    }

    @Test
    func catalogAdditionPreservesEditedAndErasedMembers() throws {
        let context = try TestSupport.makeModelContext()
        let entry = QuoteCatalogEntry(id: "audit-one", textLatin: "Original", author: "Audit", collection: .stoic)
        let first = SwiftDataQuoteRepository(modelContext: context, catalogLoader: { [entry] })
        try first.seedIfNeeded()
        let record = try #require(first.allQuotes().first)
        _ = try first.updateQuote(id: record.id, textLatin: "User edit", author: "User", source: nil, collection: .motivation)
        let addition = QuoteCatalogEntry(id: "audit-two", textLatin: "Addition", author: "Audit", collection: .stoic)
        let updated = SwiftDataQuoteRepository(modelContext: context, catalogLoader: { [entry, addition] })
        try updated.seedIfNeeded()
        #expect(try updated.allQuotes().count == 2)
        #expect(try updated.quote(id: record.id)?.textLatin == "User edit")
        try updated.eraseQuote(updated.softDeleteQuote(id: record.id))
        try updated.seedIfNeeded()
        #expect(try updated.allQuotes().map(\.textLatin) == ["Addition"])
    }

    @Test
    func legacyAdoptionPreservesUUIDBookmarksUserEditsAndDeletedBaseline() throws {
        let context = try TestSupport.makeModelContext()
        let legacyEntry = try #require(QuoteSeedCatalog.legacyIdentities().first)
        let quote = Quote(textLatin: legacyEntry.textLatin, author: legacyEntry.author)
        let originalID = quote.id
        context.insert(quote)
        let edited = Quote(textLatin: "Edited before upgrade", author: "User")
        context.insert(edited)
        let preferences = UserPreferences(savedQuoteIDs: [originalID, edited.id])
        preferences.id = UUID()
        preferences.singletonKey = nil
        preferences.catalogIdentityVersion = nil
        context.insert(preferences)
        try context.save()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().count == 6)
        let currentEntry = try #require(QuoteSeedCatalog.load().first { $0.id == legacyEntry.id })
        #expect(try repository.quote(id: originalID)?.textLatin == currentEntry.textLatin)
        #expect(try repository.quote(id: originalID)?.source == currentEntry.source)
        #expect(try repository.quote(id: edited.id)?.textLatin == "Edited before upgrade")
        let persisted = ModelContext(context.container)
        #expect(try persisted.fetch(FetchDescriptor<Quote>()).first { $0.id == originalID }?.builtInID == legacyEntry.id)
        #expect(try SwiftDataUserPreferencesRepository(modelContext: context).snapshot().savedQuoteIDs == [originalID, edited.id])
        #expect(try persisted.fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 44)
    }

    @Test
    func initializedEmptyLegacyStoreDoesNotRestoreErasedBuiltIns() throws {
        let context = try TestSupport.makeModelContext()
        let preferences = UserPreferences()
        preferences.catalogIdentityVersion = nil
        context.insert(preferences)
        try context.save()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().count == 4)
        #expect(try repository.allQuotes().allSatisfy { $0.source?.contains("RuneS") == true })
        #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 44)
    }

    @Test
    func legacyPreferenceDuplicatesKeepNewestAppearanceAndUnionLibraryMembership() throws {
        let context = try TestSupport.makeModelContext()
        let firstID = UUID()
        let secondID = UUID()
        let first = UserPreferences(selectedTheme: .obsidian, savedQuoteIDs: [firstID])
        first.id = UUID()
        first.singletonKey = nil
        first.installedPackIDs = ["havamal"]
        first.lastUpdated = Date(timeIntervalSince1970: 1)
        let second = UserPreferences(selectedTheme: .nordicDawn, savedQuoteIDs: [secondID])
        second.id = UUID()
        second.singletonKey = nil
        second.lastUpdated = Date(timeIntervalSince1970: 2)
        context.insert(first)
        context.insert(second)
        try context.save()
        let snapshot = try SwiftDataUserPreferencesRepository(modelContext: context).snapshot()
        #expect(snapshot.selectedTheme == .nordicDawn)
        #expect(snapshot.savedQuoteIDs == [firstID, secondID])
        #expect(snapshot.installedPackIDs == ["havamal"])
        #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<UserPreferences>()) == 1)
    }

    @Test
    func currentLibraryNeedsNoMigrationReadsOrWritesOnRelaunch() throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        _ = try repository.createQuote(textLatin: "My reading", author: "Author", source: nil, collection: .stoic)
        _ = try SwiftDataUserPreferencesRepository(modelContext: context).snapshot()
        #expect(try QuoteSeedCatalog.legacyIdentities().allSatisfy { $0.source == nil })
        let candidates = QuoteCatalogUpgrade.candidates(includeUnidentified: false)
        #expect(try context.fetchCount(candidates) == 0)
        let readOnly = SwiftDataQuoteRepository(modelContext: context, commit: { _ in throw TestError(message: "Unexpected write") })
        try readOnly.seedIfNeeded()
        #expect(try readOnly.purgeDeletedQuotes(before: Date()) == 0)

        let retired = Quote(textLatin: "Legacy", author: "A", isUserGenerated: true)
        retired.runicTransliterationVersion = nil
        context.insert(retired)
        try context.save()
        #expect(try context.fetch(candidates).map(\.id) == [retired.id])
        try repository.seedIfNeeded()
        #expect(try ModelContext(context.container).fetchCount(candidates) == 0)
    }

    @Test
    func concurrentActorSeedsCannotCreateDuplicateBuiltInIdentities() async throws {
        let container = try TestSupport.makeModelContainer()
        let first = QuoteProvider(modelContainer: container)
        let second = QuoteProvider(modelContainer: container)
        async let firstSeed: Void = first.seedIfNeeded()
        async let secondSeed: Void = second.seedIfNeeded()
        _ = try await (firstSeed, secondSeed)
        let records = try await first.allQuotes()
        #expect(records.count == 44)
        #expect(Set(records.map(\.id)).count == 44)
    }

}

extension QuoteCatalogTests {
    @Test
    func malformedCatalogIdentitiesAreRejectedBeforeWritesAndCanBeRetried() throws {
        let context = try TestSupport.makeModelContext()
        let entry = QuoteCatalogEntry(id: "valid", textLatin: "Wolf", author: "Reader", collection: .stoic)
        let missingID = QuoteCatalogEntry(id: "", textLatin: "Road", author: "Reader", collection: .stoic)
        for catalog in [[entry, entry], [entry, missingID]] {
            let repository = SwiftDataQuoteRepository(modelContext: context, catalogLoader: { catalog })
            #expect(throws: QuoteRepositoryError.invalidSeedData) { try repository.seedIfNeeded() }
            #expect(try repository.allQuotes().isEmpty)
            #expect(try context.fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 0)
        }
        let repository = SwiftDataQuoteRepository(modelContext: context, catalogLoader: { [entry] })
        try repository.seedIfNeeded()
        #expect(try repository.allQuotes().map(\.builtInID) == [entry.id])
    }

    @Test
    func missingAndIncompatibleBundledResourcesExposeDifferentErrors() {
        #expect(throws: QuoteRepositoryError.seedDataNotFound) {
            let _: [QuoteCatalogEntry] = try QuoteSeedCatalog.loadResource("nonexistent-catalog")
        }
        #expect(throws: QuoteRepositoryError.invalidSeedData) {
            let _: [QuotePack] = try QuoteSeedCatalog.loadResource("quotes")
        }
        let errors: [QuoteRepositoryError] = [.invalidSeedData, .seedDataNotFound, .noQuotesAvailable]
        #expect(Set(errors.map(\.userMessage)).count == errors.count)
    }

    @Test
    func legacyAdoptionRepairsUnknownCollectionsButKeepsExplicitMoves() throws {
        let context = try TestSupport.makeModelContext()
        let entries = try QuoteSeedCatalog.legacyIdentities()
        let first = try #require(entries.first { $0.collection == .stoic })
        let second = try #require(entries.first { $0.collection == .tolkien })
        let unclassified = Quote(textLatin: first.textLatin, author: first.author)
        unclassified.collectionRaw = "retired"
        let moved = Quote(textLatin: second.textLatin, author: second.author, collection: .motivation)
        context.insert(unclassified)
        context.insert(moved)
        var ids = Set<String>()
        try QuoteCatalogUpgrade.adoptLegacyLibrary(quotes: [unclassified, moved], knownIDs: &ids, in: context)
        #expect(unclassified.builtInID == first.id)
        #expect(unclassified.collection == first.collection)
        #expect(moved.builtInID == second.id)
        #expect(moved.collection == .motivation)
        #expect(ids == Set(entries.map(\.id)))
    }
}
