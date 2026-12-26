//
//  CreateEditQuoteViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Combine
import Foundation
import os
import SwiftData
import SwiftUI

// MARK: - UI State

struct CreateEditQuoteUiState {
    var quoteText: String = ""
    var author: String = ""
    var source: String = ""
    var collection: QuoteCollection = .motivation
    var runicPreview: String = ""
    var previewScript: RunicScript = .elder
    var showsSavedReading = false
    var hasConflict = false
    var transliterationWarnings: [String] = []
    var isSaving: Bool = false
    var errorMessage: String?
    var showSuccess: Bool = false
    var savedQuoteID: UUID?
}

// MARK: - Mode

enum CreateEditMode {
    case create
    case edit(QuoteRecord)

    var isAdaptation: Bool {
        if case .edit(let quote) = self { return quote.builtInID != nil }
        return false
    }

    var navigationTitle: String {
        switch self {
        case .create: "New Quote"
        case .edit(let quote): quote.builtInID == nil ? "Edit Quote" : "Version"
        }
    }

    var saveButtonTitle: String {
        switch self {
        case .create: "Save"
        case .edit(let quote): quote.builtInID == nil ? "Done" : "Save copy"
        }
    }
}

// MARK: - Validation

struct QuoteFormValidation {
    var quoteTextError: String?
    var authorError: String?
    var collectionError: String?

    var isValid: Bool {
        self.quoteTextError == nil && self.authorError == nil && self.collectionError == nil
    }
}

// MARK: - ViewModel

@MainActor
final class CreateEditQuoteViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var state = CreateEditQuoteUiState()
    @Published private(set) var validation = QuoteFormValidation()

    // MARK: - Dependencies

    let mode: CreateEditMode
    private let quoteRepository: QuoteRepository
    private let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "CreateEditQuote")

    // MARK: - Initialization

    init(quoteRepository: QuoteRepository, mode: CreateEditMode = .create) {
        self.quoteRepository = quoteRepository
        self.mode = mode

        if case .edit(let record) = mode {
            var next = CreateEditQuoteUiState()
            next.quoteText = record.textLatin
            next.author = mode.isAdaptation ? "" : record.author
            next.source = record.source ?? ""
            next.collection = record.collection
            next.previewScript = record.savedScript ?? record.storedTranslationMetadataData.flatMap {
                try? JSONDecoder().decode([TranslationResult].self, from: $0).first?.script
            } ?? .elder
            self.updateRunicPreview(in: &next)
            self.state = next
        }
    }

    // MARK: - Form Updates

    func updateQuoteText(_ text: String) {
        guard text != self.state.quoteText else { return }
        var next = self.state
        next.quoteText = text
        self.updateRunicPreview(in: &next)
        self.state = next
        if self.validation.quoteTextError != nil || QuoteInputValidation.sizeError(text) != nil {
            self.validation.quoteTextError = self.quoteTextError
        }
    }

    func updateAuthor(_ author: String) {
        self.state.author = author
        if !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.validation.authorError = nil
        }
    }

    func updateSource(_ source: String) {
        self.state.source = source
    }

    func updateCollection(_ collection: QuoteCollection) {
        self.state.collection = collection
        self.validation.collectionError = collection == .all ? QuoteInputError.invalidCollection.localizedDescription : nil
    }

    // MARK: - Validation

    private var quoteTextError: String? {
        if let error = QuoteInputValidation.sizeError(self.state.quoteText) { return error.userMessage }
        return self.state.quoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Quote text is required" : nil
    }

    func validate() -> Bool {
        var newValidation = QuoteFormValidation()
        newValidation.quoteTextError = self.quoteTextError
        if self.state.collection == .all {
            newValidation.collectionError = QuoteInputError.invalidCollection.localizedDescription
        }
        if !self.mode.isAdaptation, self.state.author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            newValidation.authorError = "Author name is required"
        }

        self.validation = newValidation
        return newValidation.isValid
    }

    // MARK: - Save

    var replacesReading: Bool {
        guard case .edit(let old) = self.mode, old.builtInID == nil,
              old.savedScript != nil || old.storedTranslationMetadataData != nil else { return false }
        return old.textLatin != self.state.quoteText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func save(asCopy: Bool = false) {
        self.state.errorMessage = nil
        guard self.validate() else { return }
        if QuoteInputValidation.sizeError(self.state.author) != nil {
            self.validation.authorError = QuoteInputError.authorTooLong.userMessage
            return
        }
        if QuoteInputValidation.sizeError(self.state.source) != nil {
            self.state.errorMessage = QuoteInputError.sourceTooLong.userMessage
            return
        }

        self.state.isSaving = true

        let trimmedText = self.state.quoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAuthor = self.state.author.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSource = self.state.source.trimmingCharacters(in: .whitespacesAndNewlines)
        let source: String? = trimmedSource.isEmpty ? nil : trimmedSource

        do {
            if case .edit(let existing) = self.mode, existing.builtInID == nil, !asCopy {
                let record = try self.quoteRepository.updateQuote(
                    id: existing.id, original: existing, textLatin: trimmedText, author: trimmedAuthor,
                    source: source, collection: self.state.collection, storedRunic: nil,
                )
                self.state.savedQuoteID = record.id
            } else {
                let attribution = self.attribution(author: trimmedAuthor, source: source)
                let record = try quoteRepository.createQuote(
                    textLatin: trimmedText,
                    author: attribution.author,
                    source: attribution.source,
                    collection: self.state.collection,
                    storedRunic: self.makeStoredRunicBundle(for: trimmedText),
                    translations: [],
                )
                self.state.savedQuoteID = record.id
            }

            self.state.isSaving = false
            self.state.showSuccess = true
        } catch {
            self.state.isSaving = false
            if let failure = error as? QuoteRepositoryError {
                self.state.hasConflict = failure == .conflictingEdit || failure == .quoteNotFound
            }
            self.state.errorMessage = error.userMessage
            self.logger.error("Save failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    // MARK: - Reset for Create Another

    func resetForNewQuote() {
        self.state = CreateEditQuoteUiState()
        self.validation = QuoteFormValidation()
    }

    // MARK: - Preview

    static func preview(mode: CreateEditMode = .create) -> CreateEditQuoteViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return CreateEditQuoteViewModel(
            quoteRepository: SwiftDataQuoteRepository(modelContext: ModelContext(container)),
            mode: mode,
        )
    }

    // MARK: - Private

    private func attribution(author: String, source: String?) -> (author: String, source: String?) {
        guard case .edit(let quote) = self.mode, quote.builtInID != nil else { return (author, source) }
        let credit = author.isEmpty || author == quote.author ? "Personal adaptation" : "Adapted by \(author)"
        let references = [source == quote.source ? nil : source, "Based on \(quote.author)", quote.source].compactMap { $0 }
        return (credit, references.joined(separator: "\n"))
    }

    private func updateRunicPreview(in state: inout CreateEditQuoteUiState) {
        state.showsSavedReading = false
        let text = state.quoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, QuoteInputValidation.sizeError(state.quoteText) == nil else {
            state.runicPreview = ""
            state.transliterationWarnings = []
            return
        }
        if case .edit(let quote) = self.mode, text == quote.textLatin, let stored = quote.runicText(for: state.previewScript) {
            state.runicPreview = stored
            state.showsSavedReading = true
            state.transliterationWarnings = []
            return
        }
        let result = RunicTransliterator.transliterate(text, to: state.previewScript)
        state.runicPreview = result.glyphOutput
        state.transliterationWarnings = result.warnings
    }

    private func makeStoredRunicBundle(for text: String) -> RunicTextBundle? {
        guard !text.isEmpty else { return nil }

        return RunicTextBundle(
            elder: RunicTransliterator.transliterate(text, to: .elder).glyphOutput,
            younger: RunicTransliterator.transliterate(text, to: .younger).glyphOutput,
            cirth: RunicTransliterator.transliterate(text, to: .cirth).glyphOutput,
        )
    }
}
