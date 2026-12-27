//
//  ModelContainerHelperTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.repository))
struct ModelContainerHelperTests {
    @Test
    func placeholderIncludesAllLibraryModelsAndKeepsWritesInItsOwnMemoryStore() throws {
        let container = ModelContainerHelper.createPlaceholderContainer()
        let other = ModelContainerHelper.createPlaceholderContainer()
        let configuration = try #require(container.configurations.first)
        #expect(configuration.isStoredInMemoryOnly)
        let context = container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<QuoteSeedReceipt>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<UserPreferences>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<TranslationRecord>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<TranslationBackfillState>()) == 0)
        context.insert(Quote(textLatin: "Only in this preview", author: "Reader"))
        try context.save()
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Quote>()) == 1)
        #expect(try other.mainContext.fetchCount(FetchDescriptor<Quote>()) == 0)
    }

    @Test
    func unavailableStoreOffersRecoveryWithoutExposingAnUnderlyingPath() {
        let unavailable = ModelContainerError.containerNotAvailable
        let failure = ModelContainerError.failedToCreate(TestError(message: "/private/library.store"))
        #expect(unavailable.userMessage == "Database is not available")
        #expect(failure.userMessage == "The library could not be opened.")
        #expect(unavailable.recoverySuggestion == "Check available storage and try to open the library again.")
        #expect(failure.recoverySuggestion == unavailable.recoverySuggestion)
    }
}
