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
        let before = model.state
        preferences.saveResult = .failure(TestError(message: "Write failed"))
        model.selectScript(.cirth)
        #expect(model.state.selectedScript == before.selectedScript)
        #expect(model.state.selectedFont == before.selectedFont)
        #expect(model.state.outputText == before.outputText)
        #expect(model.state.errorMessage?.contains("Write failed") == true)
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

        #expect(quote.author == "Runatal")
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
