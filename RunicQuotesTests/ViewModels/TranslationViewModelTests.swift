//
//  TranslationViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Combine
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct TranslationViewModelTests {
    @Test
    func failedScriptWriteKeepsTheDisplayedReading() {
        let preferences = TestPreferencesRepository()
        let model = TranslationViewModel(quoteRepository: TestQuoteRepository(), preferencesRepository: preferences)
        model.onAppear()
        model.updateInputText("Wolf")
        model.selectScript(.cirth)
        let before = model.state
        preferences.saveResult = .failure(TestError(message: "Write failed"))
        model.makeDefault()
        #expect(model.state.selectedScript == before.selectedScript)
        #expect(model.state.selectedFont == before.selectedFont)
        #expect(model.state.outputText == before.outputText)
        #expect(model.state.errorMessage == "Failed to save preferences: The operation could not be completed. Please try again.")
    }

    @Test
    func studioPublishesTheInputAndItsEvidenceTogether() throws {
        let (model, _) = try self.makeViewModel()
        model.onAppear()
        model.selectMode(.translate)
        model.updateInputText("Wolf")
        try #require(!model.state.outputText.isEmpty)
        var snapshots: [TranslationUiState] = []
        let observer = model.$state.dropFirst().sink { snapshots.append($0) }
        defer { observer.cancel() }
        model.updateInputText(String(repeating: "x", count: AppConstants.maxTranslationInputLength + 1))
        #expect(snapshots.count == 1)
        let invalid = try #require(snapshots.first)
        #expect(invalid.errorMessage != nil)
        #expect(!invalid.canSave)
        #expect(invalid.outputText.isEmpty)
        #expect(invalid.provenance.isEmpty)
        #expect(invalid.evidenceTier == nil)
        model.clearInput()
        #expect(model.state.errorMessage == nil)
    }

    @Test
    func unavailableSelectedScriptCannotSaveAnotherScriptsAvailableResult() throws {
        let (viewModel, context) = try self.makeViewModel()
        viewModel.onAppear()
        viewModel.selectMode(.translate)
        viewModel.selectScript(.elder)
        viewModel.updateInputText("Quantum tacos")
        #expect(!viewModel.state.canSave)
        viewModel.saveToLibrary()
        #expect(!viewModel.state.didSave)
        #expect(viewModel.state.errorMessage != nil)
        #expect(try SwiftDataQuoteRepository(modelContext: context).allQuotes().isEmpty)
    }

    @Test
    func ereborShowsTranscriptionAndKeepsTheEvidenceTier() throws {
        let (viewModel, _) = try self.makeViewModel()
        viewModel.onAppear()
        viewModel.selectMode(.translate)
        viewModel.selectScript(.cirth)
        viewModel.updateInputText("Under the mountain")
        #expect(viewModel.state.methodDisclosure == "Spelling transcription")
        #expect(viewModel.state.evidenceTier == .reconstructed)
        viewModel.selectMode(.transliterate)
        #expect(viewModel.state.methodDisclosure == nil)
    }

    @Test
    func translateModeProducesStructuredResult() throws {
        let (viewModel, _) = try makeViewModel()

        viewModel.onAppear()
        viewModel.selectMode(.translate)
        viewModel.selectScript(.younger)
        viewModel.updateInputText("The wolf hunts at night")

        #expect(viewModel.state.translationMode == .translate)
        #expect(viewModel.state.derivationKind == .goldExample)
        #expect(viewModel.state.resolutionStatus == .reconstructed)
        #expect(viewModel.state.supportLevel == .supported)
        #expect(viewModel.state.evidenceTier == .reconstructed)
        #expect(!viewModel.state.outputText.isEmpty)
        #expect(!viewModel.state.provenance.isEmpty)
    }

    @Test
    func saveToLibraryInTranslateModeCachesResults() throws {
        let (viewModel, context) = try makeViewModel()

        viewModel.onAppear()
        viewModel.selectMode(.translate)
        viewModel.selectScript(.younger)
        viewModel.updateInputText("The wolf hunts at night")
        viewModel.saveToLibrary()

        let quotes = try context.fetch(FetchDescriptor<Quote>())
        let quote = try #require(quotes.first)
        let translationRepository = SwiftDataTranslationRepository(modelContext: context)

        #expect(quote.author == "Anonymous")
        #expect(viewModel.state.didSave)
        #expect(try translationRepository.latestTranslation(for: quote.id, script: .younger) != nil)
    }

    @Test
    func changingTheTranslationRequestClearsSavedFeedback() throws {
        let (viewModel, _) = try self.makeViewModel()
        viewModel.onAppear()
        viewModel.updateInputText("Wolf")
        viewModel.selectMode(.translate)
        viewModel.selectScript(.younger)
        viewModel.selectFidelity(.strict)
        viewModel.selectYoungerVariant(.longBranch)

        let changes: [() -> Void] = [
            { viewModel.selectYoungerVariant(.shortTwig) },
            { viewModel.selectFidelity(.readable) },
            { viewModel.selectScript(.elder) },
            { viewModel.selectMode(.transliterate) },
            { viewModel.updateInputText("King") },
        ]
        for change in changes {
            try #require(viewModel.state.canSave)
            viewModel.saveToLibrary()
            try #require(viewModel.state.didSave)
            #expect(viewModel.state.successMessage != nil)
            change()
            #expect(!viewModel.state.didSave)
            #expect(viewModel.state.successMessage == nil)
        }
    }

    @Test
    func transliterationBuildsWordDetailsOnlyWhileExpanded() throws {
        let (model, _) = try self.makeViewModel()
        model.selectMode(.transliterate)
        model.updateInputText("  Wolf  hunts ")
        #expect(model.state.hasWordBreakdown)
        #expect(model.state.tokenBreakdown.isEmpty)
        model.setWordByWordEnabled(true)
        #expect(model.state.tokenBreakdown.map(\.sourceToken) == ["Wolf", "hunts"])
        model.updateInputText("Night")
        #expect(model.state.tokenBreakdown.map(\.glyphToken) == [model.state.outputText])
        model.setWordByWordEnabled(false)
        #expect(model.state.tokenBreakdown.isEmpty)
        model.clearInput()
        #expect(!model.state.hasWordBreakdown)
        model.setWordByWordEnabled(true)
        #expect(model.state.tokenBreakdown.isEmpty)
    }

    @Test
    func setWordByWordEnabledUpdatesState() throws {
        let (viewModel, _) = try makeViewModel()

        viewModel.onAppear()
        viewModel.setWordByWordEnabled(true)
        #expect(viewModel.state.isWordByWordEnabled)

        viewModel.setWordByWordEnabled(false)
        #expect(!viewModel.state.isWordByWordEnabled)
    }

    @Test
    func unsupportedLanguageShowsGuidance() throws {
        let (viewModel, _) = try makeViewModel()

        viewModel.onAppear()
        viewModel.selectMode(.translate)
        viewModel.updateInputText("волк ночью")

        #expect(viewModel.state.supportLevel == .unsupported)
        #expect(viewModel.state.evidenceTier == .unsupported)
        #expect(viewModel.state.userFacingWarnings.contains { $0.contains("English input only") })
    }

    private func makeViewModel() throws -> (TranslationViewModel, ModelContext) {
        let context = try TestSupport.makeModelContext()
        return (TranslationViewModel(modelContext: context), context)
    }
}

extension TranslationViewModelTests {
    @Test
    func explicitTransliterationSurvivesBackfillAndStudioTracksLibraryMembership() async throws {
        let (studio, context) = try self.makeViewModel()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        studio.onAppear()
        studio.selectMode(.transliterate)
        studio.updateInputText("Wolf")
        studio.updateAuthor("Ada")
        studio.updateCollection(.stoic)
        studio.saveToLibrary()
        let id = try #require(studio.state.savedQuoteID)
        let cache = SwiftDataTranslationRepository(modelContext: context)
        try await cache.backfillAllQuotes()
        let record = try #require(try repository.quote(id: id))
        let reconstruction = try #require(try cache.latestTranslation(for: id, script: .elder))
        let resolved = RunicPresentationResolver.resolve(RunicPresentationInput(quote: record, script: .elder), currentCache: reconstruction)
        #expect(resolved.text == studio.state.outputText)
        #expect(resolved.text != reconstruction.glyphOutput)
        #expect(resolved.source == .storedTransliteration)
        #expect(record.author == "Ada" && record.collection == .stoic)
        _ = try repository.softDeleteQuote(id: id)
        studio.refreshSavedQuote()
        #expect(!studio.state.didSave)
    }

    @Test
    func scriptStaysLocalAndEditorShowsShortTwigUntilTextChanges() throws {
        let (model, context) = try self.makeViewModel()
        let preferences = SwiftDataUserPreferencesRepository(modelContext: context)
        model.onAppear()
        model.selectScript(.younger)
        model.selectMode(.translate)
        model.selectYoungerVariant(.shortTwig)
        model.updateInputText("king night")
        model.onAppear()
        #expect(model.state.hasUnverifiedGrammar)
        #expect(try preferences.snapshot().selectedScript == .elder)
        model.makeDefault()
        #expect(try preferences.snapshot().selectedScript == .younger)
        model.saveToLibrary()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let record = try #require(try repository.allQuotes().first)
        let editor = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(record))
        editor.updateAuthor("Editor")
        #expect(!editor.replacesReading)
        #expect(editor.state.runicPreview == model.state.outputText)
        #expect(editor.state.previewScript == .younger)
        editor.updateQuoteText("Wolf")
        #expect(editor.replacesReading)
        editor.save(asCopy: true)
        #expect(try repository.quote(id: record.id) == record)
    }
}

extension TranslationViewModelTests {
    @Test
    func guidanceAndAttributionFollowTheCurrentReading() throws {
        let (model, _) = try self.makeViewModel()
        model.updateInputText("Wolf")
        #expect(model.state.sourceLanguageBanner == nil)
        #expect(model.state.fallbackSuggestion == nil)
        model.selectMode(.translate)
        model.selectScript(.younger)
        #expect(model.state.sourceLanguageBanner == "Historical translation currently supports English input only.")
        let source = try #require(model.state.provenance.first)
        #expect(model.state.primarySourceLabel == source.label)
        #expect(model.state.primarySourceDetail == source.detail)
        #expect(model.state.fallbackSuggestion == nil)
        model.updateInputText("волк")
        #expect(model.state.primarySourceLabel == nil)
        #expect(model.state.primarySourceDetail == nil)
        #expect(model.state.fallbackSuggestion == "Try Readable or Decorative to allow approximated output.")
        model.selectFidelity(.readable)
        #expect(model.state.fallbackSuggestion == "This phrase has gaps in the curated dataset for the selected script.")
        model.selectMode(.transliterate)
        #expect(model.state.fallbackSuggestion == nil)
        #expect(model.state.sourceLanguageBanner == nil)
    }

    @Test
    func appearanceLoadsCompatibleFontAndRecomputesChangedScript() {
        let preferences = TestPreferencesRepository()
        let model = TranslationViewModel(quoteRepository: TestQuoteRepository(), preferencesRepository: preferences)
        model.updateInputText("thing")
        let elder = model.state.outputText
        var snapshot = UserPreferencesSnapshot()
        snapshot.selectedFont = .babelstone
        preferences.snapshotResult = .success(snapshot)
        model.onAppear()
        #expect(model.state.selectedFont == .babelstone)
        #expect(model.state.outputText == elder)
        snapshot.selectedScript = .cirth
        preferences.snapshotResult = .success(snapshot)
        model.onAppear()
        #expect(model.state.selectedFont == .cirth)
        #expect(model.state.selectedScript == .cirth)
        #expect(model.state.outputText == "\u{E089}\u{E0A7}\u{E0A4}")
        preferences.snapshotResult = .failure(TestError(message: "private detail"))
        model.onAppear()
        #expect(model.state.errorMessage == "Failed to load preferences: The operation could not be completed. Please try again.")
        #expect(model.state.selectedScript == .cirth)
        #expect(model.state.outputText == "\u{E089}\u{E0A7}\u{E0A4}")
    }

    @Test
    func failedSavedQuoteLookupDoesNotInvalidateSaveOrDuplicateIt() throws {
        let repository = TestQuoteRepository()
        let model = TranslationViewModel(quoteRepository: repository, preferencesRepository: TestPreferencesRepository())
        model.updateInputText("Wolf")
        model.saveToLibrary()
        let savedID = try #require(model.state.savedQuoteID)
        repository.quoteError = TestError(message: "private detail")
        model.refreshSavedQuote()
        #expect(model.state.errorMessage == "The operation could not be completed. Please try again.")
        #expect(model.state.savedQuoteID == savedID)
        model.saveToLibrary()
        #expect(repository.createdQuotes.map(\.id) == [savedID])
    }

    @Test
    func togglingWordDetailsKeepsTheReadingIntact() throws {
        let (model, _) = try self.makeViewModel()
        model.updateInputText("Wolf hunts")
        let reading = model.state.outputText
        model.toggleWordByWordMode()
        #expect(model.state.isWordByWordEnabled)
        #expect(model.state.tokenBreakdown.map(\.sourceToken) == ["Wolf", "hunts"])
        model.toggleWordByWordMode()
        #expect(!model.state.isWordByWordEnabled)
        #expect(model.state.tokenBreakdown.isEmpty)
        #expect(model.state.outputText == reading)
    }

    @Test
    func blankPhraseAndOversizedAuthorCannotCreateLibraryEntries() {
        let repository = TestQuoteRepository()
        let model = TranslationViewModel(quoteRepository: repository, preferencesRepository: TestPreferencesRepository())
        model.updateInputText("  \n\t")
        model.saveToLibrary()
        #expect(model.state.errorMessage == "Enter a phrase to save.")
        model.updateInputText("Wolf")
        model.updateAuthor(String(repeating: "a", count: AppConstants.maxQuoteLength + 1))
        model.saveToLibrary()
        #expect(model.state.errorMessage == QuoteInputError.authorTooLong.userMessage)
        #expect(!model.state.isSaving && !model.state.didSave)
        #expect(repository.createdQuotes.isEmpty)
        model.updateAuthor("Ada")
        model.saveToLibrary()
        #expect(model.state.errorMessage == nil)
        #expect(repository.createdQuotes.map(\.author) == ["Ada"])
    }
}
