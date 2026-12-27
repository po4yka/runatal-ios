//
//  CreateEditQuoteViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Combine
import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct CreateEditQuoteViewModelTests {
    @Test
    func editPublishesOneMatchingPreviewPerChangedText() {
        let model = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository())
        var updates: [CreateEditQuoteUiState] = []
        let observer = model.$state.dropFirst().sink { updates.append($0) }
        defer { observer.cancel() }
        model.updateQuoteText("Wolf")
        model.updateQuoteText("Wolf")
        #expect(updates.count == 1)
        #expect(updates.first?.quoteText == "Wolf")
        #expect(updates.first?.runicPreview == RunicTransliterator.transliterate("Wolf", to: .elder).glyphOutput)
    }

    @Test
    func createModeStartsEmpty() {
        let viewModel = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository())

        #expect(viewModel.mode.navigationTitle == "New Quote")
        #expect(viewModel.state.quoteText.isEmpty)
        #expect(viewModel.state.author.isEmpty)
        #expect(viewModel.state.runicPreview.isEmpty)
        #expect(viewModel.validation.isValid)
    }

    @Test
    func editModePreloadsExistingRecord() {
        let record = TestSupport.makeQuoteRecord(
            text: "Fortune favors the bold",
            author: "Virgil",
            source: "Aeneid",
            collection: .stoic,
        )
        let viewModel = CreateEditQuoteViewModel(
            quoteRepository: TestQuoteRepository(),
            mode: .edit(record),
        )

        #expect(viewModel.mode.navigationTitle == "Edit Quote")
        #expect(viewModel.state.quoteText == "Fortune favors the bold")
        #expect(viewModel.state.author == "Virgil")
        #expect(viewModel.state.source == "Aeneid")
        #expect(viewModel.state.collection == .stoic)
        #expect(!viewModel.state.runicPreview.isEmpty)
    }

    @Test
    func updateQuoteTextRefreshesPreviewAndClearsError() {
        let viewModel = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository())
        _ = viewModel.validate()

        viewModel.updateQuoteText("The wolf hunts at night")

        #expect(viewModel.validation.quoteTextError == nil)
        #expect(!viewModel.state.runicPreview.isEmpty)
    }

    @Test
    func clearingOverlongQuoteReplacesTheLengthError() {
        let viewModel = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository())
        viewModel.updateQuoteText(String(repeating: "X", count: AppConstants.maxQuoteLength + 1))
        #expect(viewModel.validation.quoteTextError == QuoteInputError.textTooLong.localizedDescription)

        viewModel.updateQuoteText(" \n")
        #expect(viewModel.validation.quoteTextError == "Quote text is required")
        #expect(viewModel.state.runicPreview.isEmpty)

        viewModel.updateQuoteText("A shorter quote")
        #expect(viewModel.validation.quoteTextError == nil)
    }

    @Test
    func validateRequiresQuoteAndAuthor() {
        let viewModel = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository())

        #expect(!viewModel.validate())
        #expect(viewModel.validation.quoteTextError == "Quote text is required")
        #expect(viewModel.validation.authorError == "Author name is required")
    }

    @Test
    func saveCreatesQuoteAndTracksSuccess() {
        let repository = TestQuoteRepository()
        let viewModel = CreateEditQuoteViewModel(quoteRepository: repository)

        viewModel.updateQuoteText("The wolf hunts at night")
        viewModel.updateAuthor("Runatal")
        viewModel.updateSource("Saga")
        viewModel.updateCollection(.stoic)
        viewModel.save()

        #expect(repository.createdQuotes.count == 1)
        #expect(viewModel.state.isSaving == false)
        #expect(viewModel.state.showSuccess)
        #expect(viewModel.state.savedQuoteID == repository.createdQuotes.first?.id)
        #expect(repository.createdQuotes.first?.collection == .stoic)
    }

    @Test
    func saveUpdatesExistingQuoteInEditMode() {
        let record = TestSupport.makeQuoteRecord(text: "Old", author: "Author")
        let repository = TestQuoteRepository()
        let viewModel = CreateEditQuoteViewModel(
            quoteRepository: repository,
            mode: .edit(record),
        )

        viewModel.updateQuoteText("New quote")
        viewModel.updateAuthor("New author")
        viewModel.save()

        #expect(repository.updatedQuotes.count == 1)
        #expect(repository.updatedQuotes.first?.id == record.id)
        #expect(viewModel.state.savedQuoteID == record.id)
        #expect(viewModel.state.showSuccess)
    }

    @Test
    func saveSurfacesRepositoryErrors() {
        let repository = TestQuoteRepository()
        repository.createError = TestError(message: "save failed")
        let viewModel = CreateEditQuoteViewModel(quoteRepository: repository)

        viewModel.updateQuoteText("The wolf hunts at night")
        viewModel.updateAuthor("Runatal")
        viewModel.save()

        #expect(viewModel.state.errorMessage == "The operation could not be completed. Please try again.")
        #expect(viewModel.state.isSaving == false)
        #expect(viewModel.state.showSuccess == false)

        viewModel.updateAuthor("")
        viewModel.save()
        #expect(viewModel.validation.authorError == "Author name is required")
        #expect(viewModel.state.errorMessage == nil)
    }

    @Test
    func resetForNewQuoteRestoresInitialState() {
        let repository = TestQuoteRepository()
        let viewModel = CreateEditQuoteViewModel(quoteRepository: repository)
        viewModel.updateQuoteText("The wolf hunts at night")
        viewModel.updateAuthor("Runatal")
        viewModel.save()

        viewModel.resetForNewQuote()

        #expect(viewModel.state.quoteText.isEmpty)
        #expect(viewModel.state.author.isEmpty)
        #expect(viewModel.state.runicPreview.isEmpty)
        #expect(viewModel.state.showSuccess == false)
        #expect(viewModel.validation.isValid)
    }
}

extension CreateEditQuoteViewModelTests {
    @Test
    func independentEditsMergeAndConflictingTextCanBeSavedAsACopy() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let original = try repository.createQuote(textLatin: "A quiet morning", author: "Ada", source: nil, collection: .motivation)
        let first = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        let second = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        let third = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        first.updateQuoteText("A newer reading")
        first.save()
        _ = try repository.moveQuote(id: original.id, to: .stoic)
        second.updateAuthor("Nora")
        second.save()
        let merged = try #require(try repository.quote(id: original.id))
        #expect(merged.author == "Nora")
        #expect(merged.textLatin == "A newer reading")
        #expect(merged.collection == .stoic)
        third.updateQuoteText("Another draft")
        third.save()
        #expect(third.state.hasConflict && !third.state.showSuccess)
        #expect(third.state.quoteText == "Another draft")
        third.save(asCopy: true)
        #expect(third.state.savedQuoteID != original.id)
        #expect(try repository.quote(id: original.id) == merged)
        #expect(try repository.allQuotes().count == 2)
    }

    @Test
    func hiddenAndDeletedRecordsRejectStaleEditors() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataQuoteRepository(modelContext: context)
        let original = try repository.createQuote(textLatin: "Wolf", author: "Ada", source: nil, collection: .motivation)
        let editor = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        editor.updateAuthor("Nora")
        _ = try repository.hideQuote(id: original.id)
        editor.save()
        #expect(editor.state.hasConflict)
        _ = try repository.softDeleteQuote(id: original.id)
        editor.save()
        #expect(editor.state.hasConflict && !editor.state.showSuccess)
        #expect(try repository.quote(id: original.id)?.author == "Ada")
    }

    @Test
    func adaptationsRetainOriginalCreditAndLeaveTheCatalogIntact() throws {
        let context = try TestSupport.makeModelContext()
        let repository = try TestSupport.makeSeededRepository(in: context)
        let original = try #require(try repository.allQuotes().first)
        let editor = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        #expect(editor.state.author.isEmpty)
        editor.updateQuoteText("My reading")
        editor.save()
        let copyID = try #require(editor.state.savedQuoteID)
        let copy = try #require(try repository.quote(id: copyID))
        #expect(copy.isUserGenerated && copy.builtInID == nil)
        #expect(copy.author == "Personal adaptation")
        #expect(copy.source?.contains(original.author) == true)
        let signed = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        signed.updateAuthor("Nora")
        signed.save()
        let signedID = try #require(signed.state.savedQuoteID)
        #expect(try repository.quote(id: signedID)?.author == "Adapted by Nora")
        #expect(try repository.quote(id: original.id) == original)
    }
}

extension CreateEditQuoteViewModelTests {
    @Test
    func invalidCollectionAndOversizedAttributionBlockWritesUntilCorrected() throws {
        let repository = TestQuoteRepository()
        let model = CreateEditQuoteViewModel(quoteRepository: repository)
        let oversized = String(repeating: "x", count: AppConstants.maxQuoteLength + 1)
        model.updateQuoteText("  Wolf  ")
        model.updateAuthor(" Reader ")
        model.updateCollection(.all)
        model.save()
        #expect(model.validation.collectionError != nil)
        model.updateCollection(.stoic)
        #expect(model.validation.collectionError == nil)
        model.updateAuthor(oversized)
        model.save()
        #expect(model.validation.authorError == QuoteInputError.authorTooLong.userMessage)
        model.updateAuthor(" Reader ")
        model.updateSource(oversized)
        model.save()
        #expect(model.state.errorMessage == QuoteInputError.sourceTooLong.userMessage)
        #expect(!model.state.showSuccess)
        #expect(repository.createdQuotes.isEmpty)
        model.updateSource(" Book ")
        model.save()
        #expect(model.state.showSuccess)
        #expect(model.state.errorMessage == nil)
        #expect(model.validation.isValid)
        let stored = try #require(repository.createdQuotes.first)
        #expect(stored.author == "Reader")
        #expect(stored.source == "Book")
        #expect(stored.collection == .stoic)
        #expect(stored.textLatin == "Wolf")
    }

    @Test
    func revertingAnEditRestoresTheExactStudioReadingAndClearsTheReplacementWarning() {
        let quote = Quote(textLatin: "Wolf", author: "Reader", isUserGenerated: true)
        quote.savedScriptRaw = RunicScript.younger.rawValue
        quote.runicYounger = "ᚢᛚᚠᛦ"
        let model = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository(), mode: .edit(QuoteRecord(from: quote)))
        #expect(model.state.previewScript == .younger)
        #expect(model.state.showsSavedReading)
        #expect(!model.replacesReading)
        model.updateQuoteText("Road")
        #expect(model.replacesReading)
        #expect(!model.state.showsSavedReading)
        #expect(model.state.runicPreview == RunicTransliterator.transliterate("Road", to: .younger).glyphOutput)
        model.updateQuoteText("  Wolf\n")
        #expect(model.state.runicPreview == quote.runicYounger)
        #expect(model.state.showsSavedReading)
        #expect(!model.replacesReading)
        #expect(model.state.transliterationWarnings.isEmpty)
    }

    @Test
    func missingOriginalCanBeRecoveredAsAnIndependentCopy() throws {
        let repository = TestQuoteRepository()
        let original = TestSupport.makeQuoteRecord(isUserGenerated: true)
        let editor = CreateEditQuoteViewModel(quoteRepository: repository, mode: .edit(original))
        editor.updateQuoteText("Revised passage")
        repository.updateError = QuoteRepositoryError.quoteNotFound
        editor.save()
        #expect(editor.state.hasConflict)
        #expect(editor.state.savedQuoteID == nil)
        #expect(!editor.state.isSaving)
        #expect(editor.state.errorMessage == QuoteRepositoryError.quoteNotFound.userMessage)
        editor.save(asCopy: true)
        let copy = try #require(repository.createdQuotes.first)
        #expect(copy.id != original.id)
        #expect(copy.textLatin == "Revised passage")
        #expect(editor.state.savedQuoteID == copy.id)
        #expect(editor.state.showSuccess)
        #expect(editor.state.errorMessage == nil)
        #expect(repository.updatedQuotes.isEmpty)
    }
}

extension CreateEditQuoteViewModelTests {
    @Test
    func legacyTranslationMetadataSelectsPreviewScriptAndBuiltInsOfferOnlyCopies() throws {
        let quote = Quote(textLatin: "Wolf", author: "Reader")
        quote.storedTranslationMetadataData = try JSONEncoder().encode([TestSupport.makeTranslationResult(sourceText: "Wolf", script: .younger)])
        quote.runicYounger = "ᚢᛚᚠᛦ"
        let editor = CreateEditQuoteViewModel(quoteRepository: TestQuoteRepository(), mode: .edit(QuoteRecord(from: quote)))
        #expect(editor.state.previewScript == .younger)
        #expect(editor.state.runicPreview == quote.runicYounger)
        #expect(editor.mode.saveButtonTitle == "Done")
        quote.builtInID = "catalog-entry"
        let adaptation = CreateEditMode.edit(QuoteRecord(from: quote))
        #expect(adaptation.saveButtonTitle == "Save copy")
        #expect(CreateEditMode.create.saveButtonTitle == "Save")
    }
}
