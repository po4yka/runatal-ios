//
//  LibraryCoverageTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import SwiftUI
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct LibraryCoverageTests {
    @Test
    func runeSearchDistinguishesGraphNumbersFromCodePoints() {
        #expect(RuneReferenceView.matchingRunes("  24\n", script: .elder).map(\.name) == ["Othala"])
        #expect(RuneReferenceView.matchingRunes("25", script: .elder).isEmpty)
        #expect(RuneReferenceView.matchingRunes("58", script: .cirth).map(\.name) == ["Certh 58"])
        #expect(RuneReferenceView.matchingRunes("59", script: .cirth).isEmpty)
        #expect(RuneReferenceView.matchingRunes("16bd", script: .younger).map(\.glyph) == ["ᚽ"])
        #expect(RuneReferenceView.matchingRunes("ᚠ", script: .younger).map(\.name) == ["Fe"])
        #expect(RuneReferenceView.matchingRunes("  ", script: .younger).count == 16)
    }

    @Test
    func runeSearchUsesNameMeaningAndSoundWithinTheSelectedAlphabet() {
        #expect(RuneReferenceView.matchingRunes("FeHU", script: .elder).map(\.name) == ["Fehu"])
        #expect(RuneReferenceView.matchingRunes("Aurochs", script: .elder).map(\.name) == ["Uruz"])
        #expect(RuneReferenceView.matchingRunes("a/æ", script: .younger).map(\.name) == ["Ar"])
        #expect(RuneReferenceView.matchingRunes("Aurochs", script: .younger).isEmpty)
    }

    @Test
    func changingTheDefaultAlphabetReportsOnlySafeErrorsAndSupportsRetry() throws {
        let preferences = TestPreferencesRepository()
        preferences.saveResult = .failure(TestError(message: "Sensitive database path"))
        #expect(RuneReferenceView.saveDefault(.younger, in: preferences) == "The operation could not be completed. Please try again.")
        #expect(try preferences.snapshot().selectedScript == .elder)
        preferences.saveResult = .success(())
        #expect(RuneReferenceView.saveDefault(.younger, in: preferences) == nil)
        #expect(try preferences.snapshot().selectedScript == .younger)
    }
}

#if os(iOS)
    extension LibraryCoverageTests {
        @Test
        func failedArchiveLoadCanRetryAndEmptyFiltersDescribeTheirScope() async throws {
            let repository = TestQuoteRepository()
            repository.archivedQuotesError = TestError(message: "Private data")
            let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })
            let model = ArchiveViewModel(quoteProvider: provider)
            let host = await CoverageHost(ArchiveView(viewModel: model))
            defer { host.close() }

            try await #require(TestSupport.eventually { model.state.errorMessage != nil })
            #expect(model.state.errorMessage == "Failed to load archived quotes: The operation could not be completed. Please try again.")
            try #require(await host.shows("Refresh archive"))
            #expect(!host.contains("Archive is empty"))
            repository.archivedQuotesError = nil
            try #require(host.tap("Refresh archive"))
            try #require(await host.shows("Archive is empty"))
            #expect(model.state.errorMessage == nil)
            model.updateFilter(.hidden)
            try #require(await host.shows("No hidden quotes"))
            model.updateFilter(.deleted)
            #expect(await host.shows("No deleted quotes"))
        }

        @Test
        func failedBookmarkReadDoesNotShowAnEmptySavedShelf() async throws {
            let preferences = TestPreferencesRepository()
            preferences.snapshotResult = .failure(TestError(message: "Private data"))
            let model = SavedQuotesViewModel(preferencesRepository: preferences)
            let host = await CoverageHost(List {
                SavedView(quotes: [], palette: .themed(.obsidian, for: .light), savedOnly: true)
            }.environmentObject(model))
            defer { host.close() }

            try await #require(TestSupport.eventually { model.state.errorMessage != nil })
            #expect(model.state.savedIDs == nil)
            try #require(await host.shows("Refresh bookmarks"))
            #expect(!host.contains("No saved passages"))
            preferences.snapshotResult = .success(UserPreferencesSnapshot())
            try #require(host.tap("Refresh bookmarks"))
            #expect(await host.shows("No saved passages"))
            #expect(model.state.savedIDs == [])
        }

        @Test
        func emptyCollectionOffersArchiveGuidanceInsteadOfAnEditor() async throws {
            let host = await CoverageHost(List {
                SavedView(quotes: [], palette: .themed(.obsidian, for: .light))
            }.environmentObject(SavedQuotesViewModel(preferencesRepository: TestPreferencesRepository())))
            defer { host.close() }
            try #require(await host.shows("No quotes in this collection"))
            #expect(host.contains("You can restore hidden and recently deleted quotes from the Archive."))
            #expect(!host.contains("New Quote"))
        }

        @Test
        func failedBookmarkWriteLeavesThePassageUnsaved() async throws {
            let preferences = TestPreferencesRepository()
            preferences.saveResult = .failure(TestError(message: "Could not write"))
            let model = SavedQuotesViewModel(preferencesRepository: preferences)
            let quote = try #require(LibraryQuote(from: TestSupport.makeQuoteRecord()))
            let host = await CoverageHost(NavigationStack {
                List {
                    SavedView(quotes: [quote], palette: .themed(.obsidian, for: .light))
                }
            }.environmentObject(model))
            defer { host.close() }

            try await #require(TestSupport.eventually { model.state.savedIDs != nil })
            try #require(await host.shows("Save"))
            try #require(host.tap("Save"))
            try #require(await host.shows("Couldn’t update the bookmark. The operation could not be completed. Please try again."))
            #expect(!host.contains("Remove from Saved"))
            #expect(model.state.savedIDs == [])
            #expect(preferences.saveCalls.last?.savedQuoteIDs == [quote.id])
        }

        @Test
        func libraryCanReloadAfterAReadFailureAtAccessibilitySize() async throws {
            let repository = TestQuoteRepository()
            repository.allQuotesError = TestError(message: "Private data")
            let provider = try QuoteProvider(modelContainer: TestSupport.makeModelContainer(), repositoryFactory: { _ in repository })
            let model = SearchViewModel(quoteProvider: provider)
            let host = await CoverageHost(
                NavigationStack {
                    SearchView(
                        viewModel: model,
                        createEditQuoteViewBuilder: CreateEditQuoteViewBuilder { mode, handler in
                            CreateEditQuoteView(viewModel: .preview(mode: mode), mode: mode, onSaved: handler)
                        },
                        archiveViewBuilder: ArchiveViewBuilder { ArchiveView(viewModel: .preview()) },
                    )
                }
                .dynamicTypeSize(.accessibility1)
                .environmentObject(FeatureDiscoveryController())
                .environmentObject(SavedQuotesViewModel(preferencesRepository: TestPreferencesRepository()))
                .environmentObject(QuoteNavigationCoordinator())
                .environmentObject(AppSearchCoordinator()),
            )
            defer { host.close() }

            try #require(await host.shows("Couldn’t load the library"))
            repository.allQuotesError = nil
            let record = TestSupport.makeQuoteRecord()
            repository.allQuotesValue = [record]
            try #require(host.tap("Try again"))
            try await #require(TestSupport.eventually { model.state.filteredQuotes.map(\.id) == [record.id] })
            #expect(await host.shows("\(record.textLatin), \(record.author)"))
            #expect(!host.contains("Couldn’t load the library"))
            #expect(model.state.errorMessage == nil)
        }

        @Test
        func emptyCatalogAndUnavailablePreferencesHaveDifferentRecoveryActions() async throws {
            let preferences = TestPreferencesRepository()
            preferences.snapshotResult = .failure(TestError(message: "Read failed"))
            let host = await CoverageHost(
                QuotePacksView(loadCatalog: { [] })
                    .dynamicTypeSize(.accessibility1)
                    .environment(\.userPreferencesRepository, preferences),
            )
            defer { host.close() }

            try #require(await host.shows("Couldn’t load quote packs"))
            #expect(!host.contains("No quote packs available"))
            preferences.snapshotResult = .success(UserPreferencesSnapshot())
            try #require(host.tap("Try again"))
            #expect(await host.shows("No quote packs available"))
            #expect(!host.contains("Try again"))
        }

        @Test
        func packChecksTheLibraryBeforeInstallAndRemainsAvailableAfterWriteFailure() async throws {
            let preferences = TestPreferencesRepository()
            preferences.snapshotResult = .failure(TestError(message: "Read failed"))
            let pack = try #require(QuotePack.loadCatalog().first)
            var attemptedIDs: [String] = []
            let host = await CoverageHost(QuotePackDetailContent(pack: pack, palette: .themed(.obsidian, for: .light)) { id in
                attemptedIDs.append(id)
                throw CocoaError(.fileWriteOutOfSpace)
            }.environment(\.userPreferencesRepository, preferences))
            defer { host.close() }

            let install = pack.quoteCount == 1 ? "Install 1 quote" : "Install \(pack.quoteCount) quotes"
            try #require(await host.shows("Try again"))
            #expect(!host.contains(install))
            preferences.snapshotResult = .success(UserPreferencesSnapshot())
            try #require(host.tap("Try again"))
            try #require(await host.shows(install))
            try #require(host.tap(install))
            #expect(await host.shows("Couldn’t install the pack. Free up space on your device and try again."))
            #expect(attemptedIDs == [pack.id])
            #expect(host.contains(install))
            #expect(!host.contains("Installed"))
        }

        @Test
        func runeInscriptionDisplaysItsCatalogIdentifierAlongsideTheCitation() async throws {
            let source = "RuneS: Vimose comb; DR 207 / KJ 26 / Fyn 19; https://www.runesdb.de/en/find/20; CC-BY-SA-4.0"
            let host = await CoverageHost(QuoteSourceSheet(source: source))
            defer { host.close() }
            try #require(await host.shows("Done"))
            #expect(QuoteSourceSheet.title(for: source) == "RuneS · DR 207")
            #expect(QuoteSourceSheet.webURL(in: source)?.absoluteString == "https://www.runesdb.de/en/find/20")
            let citation = try #require(host.image()?.pngData())
            let plainHost = await CoverageHost(QuoteSourceSheet(source: "Vimose comb"))
            defer { plainHost.close() }
            try #require(await plainHost.shows("Done"))
            let plain = try #require(plainHost.image()?.pngData())
            #expect(plain != citation)
        }

        @Test
        func conflictOffersACopyAndReturnsTheNewIdentifierWithoutOverwriting() async throws {
            let repository = TestQuoteRepository()
            repository.updateError = QuoteRepositoryError.conflictingEdit
            let original = TestSupport.makeQuoteRecord(isUserGenerated: true)
            let mode = CreateEditMode.edit(original)
            let model = CreateEditQuoteViewModel(quoteRepository: repository, mode: mode)
            model.updateQuoteText("A revised reading")
            var savedID: UUID?
            let host = await CoverageHost(NavigationStack {
                CreateEditQuoteView(viewModel: model, mode: mode) { savedID = $0 }
            })
            defer { host.close() }

            try #require(await host.shows("Done"))
            try #require(host.tap("Done"))
            try await #require(TestSupport.eventually { model.state.hasConflict })
            #expect(model.state.errorMessage == QuoteRepositoryError.conflictingEdit.userMessage)
            #expect(savedID == nil)
            _ = try #require(host.image())
            model.save(asCopy: true)
            try await #require(TestSupport.eventually { savedID != nil })
            let copy = try #require(repository.createdQuotes.first)
            #expect(copy.id == savedID)
            #expect(copy.id != original.id)
            #expect(copy.textLatin == "A revised reading")
            #expect(repository.updatedQuotes.isEmpty)
        }

        @Test
        func adaptationCreditsTheSourceAndWarnsAboutUnsupportedCharacters() async throws {
            let quote = Quote(textLatin: "A passage", author: "Sigrid")
            quote.builtInID = "catalog-entry"
            let mode = CreateEditMode.edit(QuoteRecord(from: quote))
            let repository = TestQuoteRepository()
            let model = CreateEditQuoteViewModel(quoteRepository: repository, mode: mode)
            let host = await CoverageHost(NavigationStack { CreateEditQuoteView(viewModel: model, mode: mode) })
            defer { host.close() }
            try #require(await host.shows("Save copy"))
            let before = try #require(host.image()?.pngData())
            model.updateQuoteText("A passage Ω")
            #expect(model.state.transliterationWarnings == ["Some characters could not be converted and were kept unchanged: Ω"])
            let after = try #require(host.image()?.pngData())
            #expect(before != after)
            try #require(host.tap("Save copy"))
            try await #require(TestSupport.eventually { model.state.showSuccess })
            #expect(repository.createdQuotes.first?.source == "Based on Sigrid")
        }

        @Test
        func storedAllFilterRequiresARealCollectionBeforeSaving() async throws {
            let context = try TestSupport.makeModelContext()
            let original = Quote(textLatin: "My old passage", author: "Sigrid", isUserGenerated: true)
            original.collectionRaw = "All"
            context.insert(original)
            try context.save()
            let repository = SwiftDataQuoteRepository(modelContext: context)
            let record = try #require(try repository.quote(id: original.id))
            #expect(record.collection == .all)
            let mode = CreateEditMode.edit(record)
            let model = CreateEditQuoteViewModel(quoteRepository: repository, mode: mode)
            let host = await CoverageHost(NavigationStack { CreateEditQuoteView(viewModel: model, mode: mode) })
            defer { host.close() }
            try #require(await host.shows("Done"))
            try #require(host.tap("Done"))
            try await #require(TestSupport.eventually { model.validation.collectionError != nil })
            #expect(model.validation.collectionError == QuoteInputError.invalidCollection.localizedDescription)
            #expect(!model.state.showSuccess)
            _ = try #require(host.image())
            model.updateCollection(.stoic)
            try #require(host.tap("Done"))
            try await #require(TestSupport.eventually { model.state.showSuccess })
            #expect(try repository.quote(id: original.id)?.collection == .stoic)
        }
    }
#endif
