//
//  TranslationViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Combine
import Foundation
import os
import SwiftData
import SwiftUI

private let translationMaxInputLength = AppConstants.maxTranslationInputLength

struct TranslationUiState {
    var inputText: String = ""
    var selectedScript: RunicScript = .elder
    var selectedFont: RunicFont = .noto
    var translationMode: TranslationMode = .default
    var selectedFidelity: TranslationFidelity = .default
    var selectedYoungerVariant: YoungerFutharkVariant = .default
    var outputText: String = ""
    var normalizedForm: String?
    var diplomaticForm: String?
    var resolutionStatus: TranslationResolutionStatus?
    var supportLevel: TranslationSupportLevel?
    var evidenceTier: TranslationEvidenceTier?
    var readingSource: RunicPresentationSource?

    var derivationKind: TranslationDerivationKind?
    var notes: [String] = []
    var provenance: [TranslationProvenanceEntry] = []
    var tokenBreakdown: [TranslationTokenBreakdown] = []
    var unresolvedTokens: [String] = []
    var attestationRefs: [String] = []
    var inputLanguage: TranslationSourceLanguage = .english
    var userFacingWarnings: [String] = []
    var isWordByWordEnabled = false
    var isSaving = false
    var errorMessage: String?
    var successMessage: String?
    var savedQuoteID: UUID?
    var didSave: Bool { self.savedQuoteID != nil }
    var author = ""
    var collection: QuoteCollection = .motivation

    var hasWordBreakdown: Bool {
        self.translationMode == .transliterate ? !self.outputText.isEmpty : !self.tokenBreakdown.isEmpty
    }

    var hasUnverifiedGrammar: Bool {
        self.selectedFidelity == .strict && self.derivationKind == .tokenComposed &&
            self.resolutionStatus == .approximated && self.selectedScript == .younger
    }

    var methodDisclosure: String? {
        guard self.resolutionStatus != .unavailable,
              let readingSource, readingSource == .structuredTranscription || readingSource == .mixedAdaptation
        else { return nil }
        return readingSource.shareDisclosureTitle
    }

    mutating func clearReading() {
        self.outputText = ""
        self.normalizedForm = nil
        self.diplomaticForm = nil
        self.notes = []
        self.provenance = []
        self.tokenBreakdown = []
        self.unresolvedTokens = []
        self.attestationRefs = []
        self.inputLanguage = .english
        self.userFacingWarnings = []
        self.resolutionStatus = nil
        self.supportLevel = nil
        self.readingSource = nil
        self.evidenceTier = nil
        self.derivationKind = nil
    }

    mutating func clearSaveConfirmation() {
        self.savedQuoteID = nil
        self.successMessage = nil
    }

    var remainingCharacters: Int {
        max(0, translationMaxInputLength - self.inputText.count)
    }

    var isInputEmpty: Bool {
        self.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canSave: Bool {
        guard TranslationInputError.sizeError(self.inputText) == nil, !self.isInputEmpty, !self.outputText.isEmpty, !self.isSaving else { return false }
        return self.translationMode == .transliterate || (self.resolutionStatus != nil && self.resolutionStatus != .unavailable)
    }

    var fallbackSuggestion: String? {
        guard self.translationMode == .translate, self.resolutionStatus == .unavailable else { return nil }
        if self.selectedFidelity == .strict {
            return "Try Readable or Decorative to allow approximated output."
        }
        return "This phrase has gaps in the curated dataset for the selected script."
    }

    var sourceLanguageBanner: String? {
        guard self.translationMode == .translate else { return nil }
        return "Historical translation currently supports English input only."
    }

    var primarySourceLabel: String? {
        self.provenance.first?.label
    }

    var primarySourceDetail: String? {
        self.provenance.first?.detail ?? self.provenance.first?.sourceWork
    }
}

@MainActor
final class TranslationViewModel: ObservableObject {
    @Published private(set) var state = TranslationUiState()

    private var hasLocalScript = false
    private let quoteRepository: QuoteRepository
    private let preferencesRepository: any UserPreferencesRepository
    private let translationService: HistoricalTranslationService
    private let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "Translation")

    init(
        quoteRepository: QuoteRepository,
        preferencesRepository: any UserPreferencesRepository,
        translationService: HistoricalTranslationService = HistoricalTranslationService(),
    ) {
        self.quoteRepository = quoteRepository
        self.preferencesRepository = preferencesRepository
        self.translationService = translationService
    }

    convenience init(
        modelContext: ModelContext,
        translationService: HistoricalTranslationService = HistoricalTranslationService(),
    ) {
        self.init(
            quoteRepository: SwiftDataQuoteRepository(
                modelContext: modelContext,
            ),
            preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: modelContext),
            translationService: translationService,
        )
    }

    func onAppear() {
        do {
            let preferences = try self.preferencesRepository.snapshot()
            self.refreshSavedQuote()
            guard !self.hasLocalScript else { return }
            let font = preferences.selectedFont.isCompatible(with: preferences.selectedScript)
                ? preferences.selectedFont
                : RunicFontConfiguration.recommendedFont(for: preferences.selectedScript)
            if self.state.selectedScript != preferences.selectedScript {
                self.updateReading {
                    $0.selectedScript = preferences.selectedScript
                    $0.selectedFont = font
                }
            } else if self.state.selectedFont != font {
                self.state.selectedFont = font
            }
        } catch {
            self.state.errorMessage = "Failed to load preferences: \(error.userMessage)"
        }
    }

    func updateInputText(_ text: String) {
        self.updateReading { $0.inputText = text }
    }

    func selectMode(_ mode: TranslationMode) {
        self.updateReading { $0.translationMode = mode }
    }

    func selectScript(_ script: RunicScript) {
        self.hasLocalScript = true
        self.updateReading {
            $0.selectedScript = script
            $0.selectedFont = RunicFontConfiguration.recommendedFont(for: script)
        }
    }

    func makeDefault() {
        do {
            try self.preferencesRepository.apply([.script(self.state.selectedScript)])
            self.hasLocalScript = false
            self.state.errorMessage = nil
        } catch {
            self.state.errorMessage = "Failed to save preferences: \(error.userMessage)"
        }
    }

    func refreshSavedQuote() {
        guard let id = self.state.savedQuoteID else { return }
        do {
            guard let record = try self.quoteRepository.quote(id: id), !record.isHidden, !record.isDeleted,
                  record.textLatin == self.state.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
            else {
                self.state.clearSaveConfirmation()
                return
            }
        } catch {
            self.state.errorMessage = error.userMessage
        }
    }

    func updateAuthor(_ author: String) { self.state.author = author }
    func updateCollection(_ collection: QuoteCollection) { self.state.collection = collection }

    private var author: String {
        let name = self.state.author.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Anonymous" : name
    }

    func selectFidelity(_ fidelity: TranslationFidelity) {
        self.updateReading { $0.selectedFidelity = fidelity }
    }

    func selectYoungerVariant(_ variant: YoungerFutharkVariant) {
        self.updateReading { $0.selectedYoungerVariant = variant }
    }

    func clearInput() {
        self.updateInputText("")
    }

    func toggleWordByWordMode() {
        self.setWordByWordEnabled(!self.state.isWordByWordEnabled)
    }

    func setWordByWordEnabled(_ enabled: Bool) {
        guard enabled != self.state.isWordByWordEnabled else { return }
        var next = self.state
        next.isWordByWordEnabled = enabled
        if next.translationMode == .transliterate {
            next.tokenBreakdown = enabled && next.hasWordBreakdown
                ? self.buildTransliterationBreakdown(for: next.inputText, script: next.selectedScript)
                : []
        }
        self.state = next
    }

    func saveToLibrary() {
        guard !self.state.didSave else { return }
        if let message = TranslationInputError.sizeError(self.state.inputText) {
            self.state.errorMessage = message
            return
        }
        if QuoteInputValidation.sizeError(self.state.author) != nil {
            self.state.errorMessage = QuoteInputError.authorTooLong.userMessage
            return
        }
        let input = self.state.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            self.state.errorMessage = "Enter a phrase to save."
            return
        }

        self.state.isSaving = true
        self.state.errorMessage = nil
        self.state.clearSaveConfirmation()

        do {
            let savedQuote: QuoteRecord
            let saveMessage: String
            switch self.state.translationMode {
            case .transliterate:
                (savedQuote, saveMessage) = try self.saveTransliterationQuote(
                    input: input,
                    quoteRepository: self.quoteRepository,
                )

            case .translate:
                (savedQuote, saveMessage) = try self.saveStructuredQuote(
                    input: input,
                    quoteRepository: self.quoteRepository,
                )
            }

            self.state.isSaving = false
            self.state.successMessage = saveMessage
            self.state.savedQuoteID = savedQuote.id
        } catch {
            self.state.isSaving = false
            self.state.errorMessage = error.userMessage
            self.logger.error("Failed to save translation flow quote: \(error.localizedDescription, privacy: .private)")
        }
    }

    static func preview() -> TranslationViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        let context = ModelContext(container)
        return TranslationViewModel(
            quoteRepository: SwiftDataQuoteRepository(
                modelContext: context,
            ),
            preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: context),
        )
    }

    /// Observers must never see a new request with the previous passage or its evidence.
    private func updateReading(_ change: (inout TranslationUiState) -> Void) {
        var next = self.state
        change(&next)
        next.clearSaveConfirmation()
        next.clearReading()
        next.errorMessage = nil
        defer { self.state = next }
        if let message = TranslationInputError.sizeError(next.inputText) {
            next.errorMessage = message
            return
        }
        let input = next.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }

        switch next.translationMode {
        case .transliterate:
            let result = RunicTransliterator.transliterate(input, to: next.selectedScript)
            next.outputText = result.glyphOutput
            next.userFacingWarnings = result.warnings
            if next.isWordByWordEnabled {
                next.tokenBreakdown = self.buildTransliterationBreakdown(for: input, script: next.selectedScript)
            }

        case .translate:
            let result = self.translationService.translate(
                text: input,
                script: next.selectedScript,
                fidelity: next.selectedFidelity,
                youngerVariant: next.selectedYoungerVariant,
                sourceLanguage: .english,
            )
            next.outputText = result.glyphOutput
            next.normalizedForm = result.normalizedForm.nilIfEmpty
            next.diplomaticForm = result.diplomaticForm.nilIfEmpty
            next.resolutionStatus = result.resolutionStatus
            next.supportLevel = result.supportLevel
            next.readingSource = RunicPresentationResolver.source(for: result.historicalStage)
            next.evidenceTier = result.evidenceTier
            next.derivationKind = result.derivationKind
            next.notes = result.notes
            next.provenance = result.provenance
            next.tokenBreakdown = result.tokenBreakdown
            next.unresolvedTokens = result.unresolvedTokens
            next.attestationRefs = result.attestationRefs
            next.inputLanguage = result.inputLanguage
            next.userFacingWarnings = result.userFacingWarnings
        }
    }

    private func buildTransliterationBreakdown(
        for text: String,
        script: RunicScript,
    ) -> [TranslationTokenBreakdown] {
        text
            .split(whereSeparator: \.isWhitespace)
            .map { word in
                let token = String(word)
                let normalized = token.lowercased()
                return TranslationTokenBreakdown(
                    sourceToken: token,
                    normalizedToken: normalized,
                    diplomaticToken: normalized,
                    glyphToken: RunicTransliterator.transliterate(token, to: script).glyphOutput,
                    resolutionStatus: .reconstructed,
                    provenance: [],
                )
            }
    }

    private func saveTransliterationQuote(
        input: String,
        quoteRepository: QuoteRepository,
    ) throws -> (QuoteRecord, String) {
        let bundle = RunicTextBundle(
            elder: RunicTransliterator.transliterate(input, to: .elder).glyphOutput,
            younger: RunicTransliterator.transliterate(input, to: .younger).glyphOutput,
            cirth: RunicTransliterator.transliterate(input, to: .cirth).glyphOutput,
            savedScript: self.state.selectedScript,
        )
        let savedQuote = try quoteRepository.createQuote(
            textLatin: input,
            author: self.author,
            source: nil,
            collection: self.state.collection,
            storedRunic: bundle,
            translations: [],
        )
        return (savedQuote, String(localized: "translation.save.success"))
    }

    private func saveStructuredQuote(
        input: String,
        quoteRepository: QuoteRepository,
    ) throws -> (QuoteRecord, String) {
        let results = self.translationService.translateAllAvailable(
            text: input,
            fidelity: self.state.selectedFidelity,
            youngerVariant: self.state.selectedYoungerVariant,
            sourceLanguage: .english,
        )
        guard results.contains(where: { $0.script == self.state.selectedScript && $0.isAvailable }) else {
            throw TranslationSaveError.noStructuredTranslationsAvailable
        }
        let bundle = RunicTextBundle(
            elder: results.first(where: { $0.script == .elder && $0.isAvailable })?.glyphOutput,
            younger: results.first(where: { $0.script == .younger && $0.isAvailable })?.glyphOutput,
            cirth: results.first(where: { $0.script == .cirth && $0.isAvailable })?.glyphOutput,
            savedScript: self.state.selectedScript,
        )
        let savedQuote = try quoteRepository.createQuote(
            textLatin: input,
            author: self.author,
            source: nil,
            collection: self.state.collection,
            storedRunic: bundle,
            translations: results,
        )
        return (savedQuote, String(localized: "translation.save.success.structured"))
    }
}

private enum TranslationSaveError: UserFacingError {
    case noStructuredTranslationsAvailable

    var errorDescription: String? {
        switch self {
        case .noStructuredTranslationsAvailable:
            "No structured result is available for the selected script."
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
