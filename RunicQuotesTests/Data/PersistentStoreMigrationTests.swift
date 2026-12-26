//
//  PersistentStoreMigrationTests.swift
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
struct PersistentStoreMigrationTests {
    #if DEBUG
        @Test
        func resetOnlyRemovesTheIsolatedUITestStore() throws {
            let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let library = directory.appending(path: "default.store")
            let savedData = Data("existing library".utf8)
            try savedData.write(to: library)
            let reset = ["UI_TEST_RESET_PERSISTENT_STORE": "1"]
            #expect(try UITestPersistentStoreConfigurator.prepareStore(environment: reset, baseDirectory: directory) == nil)
            let testURL = try #require(try UITestPersistentStoreConfigurator.prepareStore(environment: ["UI_TESTING": "1"], baseDirectory: directory))
            try savedData.write(to: testURL)
            let environment = ["UI_TESTING": "1", "UI_TEST_RESET_PERSISTENT_STORE": "1"]
            #expect(try UITestPersistentStoreConfigurator.prepareStore(environment: environment, baseDirectory: directory) == testURL)
            #expect(!FileManager.default.fileExists(atPath: testURL.path))
            #expect(try Data(contentsOf: library) == savedData)
        }
    #endif

    @Test
    func actualLegacyStoreUpgradePreservesQuotesBookmarksAndDuplicatePreferenceData() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "runatal-migration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        try UITestPersistentStoreConfigurator.installLegacyStore(at: storeURL, withLegacyPreferences: true)
        // The legacy fixture needs its main-queue context. Migrate the file and import the
        // catalog in a separate context so view model tests can process their main actor events.
        try await Task.detached {
            try Self.verifyMigratedStore(at: storeURL)
            try Self.verifyReopenedStore(at: storeURL)
        }.value
    }

    private nonisolated static func verifyReopenedStore(at storeURL: URL) throws {
        let schema = Schema([Quote.self, QuoteSeedReceipt.self, UserPreferences.self, TranslationRecord.self, TranslationBackfillState.self])
        let config = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: config)
        let context = ModelContext(container)
        let repository = SwiftDataQuoteRepository(modelContext: context)
        try repository.seedIfNeeded()
        let visible = try repository.allQuotes()
        let receipts = try context.fetch(FetchDescriptor<QuoteSeedReceipt>()).filter { $0.seedID.hasPrefix("pack:") }
        #expect(receipts.count == 80)
        #expect(receipts.filter { $0.quoteID == nil }.count == 15)
        #expect(Set(receipts.compactMap(\.quoteID)).count == 65)
        #expect(visible.count == 70)
        let legacy = try #require(visible.first { $0.textLatin == UITestPersistentStoreConfigurator.legacyQuoteText })
        let snapshot = try SwiftDataUserPreferencesRepository(modelContext: context).snapshot()
        #expect(snapshot.savedQuoteIDs == [legacy.id, UITestPersistentStoreConfigurator.legacyArchivedQuoteID])
    }

    private nonisolated static func verifyMigratedStore(at storeURL: URL) throws {
        let schema = Schema([Quote.self, QuoteSeedReceipt.self, UserPreferences.self, TranslationRecord.self, TranslationBackfillState.self])
        let config = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: config)
        let context = ModelContext(container)
        let before = try #require(context.fetch(FetchDescriptor<Quote>()).first { !$0.isSoftDeleted })
        #expect(before.id.uuidString == "7B5D7832-E0A4-4E76-91F1-D06F3559E3A5")
        #expect(before.textLatin == UITestPersistentStoreConfigurator.legacyQuoteText)
        #expect(!before.isHidden && !before.isSoftDeleted)
        #expect(before.runicElder == "ᛚᛖᚷᚨᚲᛁ")
        #expect(before.runicYounger == "ᛚᛁᚴᚨᛋᛁ")
        #expect(before.runicCirth == "legacy")
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        let snapshot = try preferences.snapshot()
        #expect(snapshot.selectedTheme == .nordicDawn)
        #expect(snapshot.selectedScript == .younger)
        #expect(snapshot.selectedFont == .babelstone)
        #expect(snapshot.savedQuoteIDs == [before.id, UITestPersistentStoreConfigurator.legacyArchivedQuoteID])
        #expect(snapshot.installedPackIDs == ["havamal", "meditations"])
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        try quotes.seedIfNeeded()
        let after = try #require(try quotes.quote(id: before.id))
        #expect(after.textLatin == before.textLatin)
        #expect(after.runicCirth == "\u{E09E}\u{E0AF}\u{E092}\u{E0B1}\u{E091}\u{E0A8}")
        #expect(!after.isHidden && !after.isDeleted)
        // The old library lacks 12 Hávamál and 3 Meditations entries. A pack must respect their removal.
        let visible = try quotes.allQuotes()
        #expect(visible.count == 70)
        #expect(visible.filter { $0.source?.contains("Project Gutenberg") == true }.count == 65)
        #expect(try preferences.snapshot().savedQuoteIDs == [before.id, UITestPersistentStoreConfigurator.legacyArchivedQuoteID])
        let archived = try #require(quotes.archivedQuotes().first)
        #expect(archived.id == UITestPersistentStoreConfigurator.legacyArchivedQuoteID)
        #expect(archived.isDeleted && !archived.isHidden)
        #expect(archived.deletedAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(archived.runicCirth == "\u{E09E}\u{E0AF}\u{E092}\u{E0B1}\u{E091}\u{E0A8}-\u{E087}\u{E08B}\u{E0B1}\u{E0B9}\u{E0A1}")
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<UserPreferences>()) == 1)
    }
}
