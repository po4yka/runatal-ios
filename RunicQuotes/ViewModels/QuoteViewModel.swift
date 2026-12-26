//
//  QuoteViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 07.10.25.
//

import Combine
import Foundation
import SwiftData
import SwiftUI

/// UI state for the quote view
struct QuoteUiState {
    var runicText: String = ""
    var runicWarnings: [String] = []
    var isRunicRenderingAvailable = true
    var currentTranslation: TranslationResult?
    var savedTranslationArtifact: TranslationResult?
    var runicPresentationSource: RunicPresentationSource = .storedTransliteration
    var runicEvidenceTier: TranslationEvidenceTier?
    var runicPrimarySourceLabel: String?
    var latinText: String = ""
    var author: String = ""
    var quoteSource: String?
    var currentQuoteID: UUID?
    var isCurrentQuoteSaved: Bool = false
    var currentScript: RunicScript = .elder
    var currentFont: RunicFont = .noto
    var currentReadingMode: WidgetMode = .daily
    var currentCollection: QuoteCollection = .all
    var currentTheme: AppTheme = .obsidian
    var isLoading: Bool = true
    var errorMessage: String?
    var actionErrorMessage: String?
    var isTemporaryScript = false
    var archived: QuoteRecord?
    var evidenceUnavailable = false
}

/// ViewModel for the main quote display screen
@MainActor
final class QuoteViewModel: ObservableObject {
    @Published private(set) var state = QuoteUiState()

    private let quoteProvider: any QuoteReading
    let translationProvider: any QuoteTranslationReading
    private let preferencesRepository: any UserPreferencesRepository
    private var preferences = UserPreferencesSnapshot()
    private var currentQuoteRecordCache: QuoteRecord?
    private(set) var isLibraryDetail = false
    private var acceptsPassiveLoads = true
    private var desiredSelection: Selection = .daily
    private let now: () -> Date
    private var dailySelectionDate: Date?
    private var desiredMode: WidgetMode = .daily
    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?
    private var retryAction: (id: UUID, action: () -> Void)?
    private var defaultScriptAtOpen: RunicScript?
    private var presentationScriptOverride: RunicScript?
    private var presentationCollectionOverride: QuoteCollection?

    init(
        quoteProvider: any QuoteReading,
        translationProvider: any QuoteTranslationReading,
        preferencesRepository: any UserPreferencesRepository,
        now: @escaping () -> Date = Date.init,
    ) {
        self.now = now
        self.quoteProvider = quoteProvider
        self.translationProvider = translationProvider
        self.preferencesRepository = preferencesRepository
    }

    func onAppear(isLibraryDetail: Bool = false, initialPassageID: UUID? = nil) {
        self.isLibraryDetail = isLibraryDetail
        self.acceptsPassiveLoads = true
        self.beginLoad(selection: initialPassageID.map(Selection.focus) ?? self.retainedSelection)
    }

    func onCalendarDayChanged() {
        guard self.acceptsPassiveLoads, self.needsDailyRefresh else { return }
        self.refresh()
    }

    func onDisappear() {
        self.acceptsPassiveLoads = false
        self.loadGeneration += 1
        self.loadTask?.cancel()
        self.loadTask = nil
    }

    func useDefaultScript() {
        self.presentationScriptOverride = nil
        self.beginLoad(selection: self.retainedSelection)
    }

    func onNextQuoteTapped() {
        self.presentationScriptOverride = nil
        self.presentationCollectionOverride = nil
        self.beginLoad(selection: .random, mode: .random)
    }

    /// Return the persisted bookmark state. A failed write has no success feedback.
    @discardableResult
    func onToggleSaveTapped() -> Bool? {
        guard let id = self.state.currentQuoteID else { return nil }
        guard self.persistPreferences([.toggleSavedQuote(id)]) else {
            let wasSaved = self.state.isCurrentQuoteSaved
            self.retryAction = (id, { [weak self] in
                guard let self, self.state.isCurrentQuoteSaved == wasSaved else { return }
                self.onToggleSaveTapped()
            })
            self.state.actionErrorMessage = "Could not update the bookmark. " + (self.state.actionErrorMessage ?? "")
            return nil
        }
        let saved = self.preferences.isQuoteSaved(id)
        self.state.isCurrentQuoteSaved = saved
        if self.state.isLoading { self.beginLoad(selection: self.retainedSelection) }
        return saved
    }

    func onScriptChanged(_ script: RunicScript) {
        guard self.persistPreferences([.script(script)]) else { return }
        self.presentationScriptOverride = nil
        self.beginLoad(selection: self.retainedSelection)
    }

    func onFontChanged(_ font: RunicFont) {
        guard self.persistPreferences([.font(font)]) else { return }
        self.presentationScriptOverride = nil
        self.beginLoad(selection: self.retainedSelection)
    }

    func onCollectionChanged(_ collection: QuoteCollection) {
        guard self.persistPreferences([.collection(collection)]) else { return }
        self.presentationScriptOverride = nil
        self.presentationCollectionOverride = nil
        self.beginLoad(selection: self.selection(for: self.desiredMode))
    }

    func onQuoteSaved(_ id: UUID) {
        if id != self.state.currentQuoteID { self.presentationScriptOverride = nil }
        self.beginLoad(selection: .focus(id))
    }

    func refresh() {
        self.presentationScriptOverride = nil
        self.beginLoad(selection: .daily, mode: .daily)
    }

    func showQuote(withID id: UUID) {
        self.presentationScriptOverride = nil
        self.beginLoad(selection: .focus(id))
    }

    private func canUpdateBookmark(using updated: UserPreferencesSnapshot) -> Bool {
        !self.state.isLoading && updated.selectedScript == self.preferences.selectedScript &&
            updated.selectedFont == self.preferences.selectedFont && updated.selectedTheme == self.preferences.selectedTheme &&
            updated.selectedCollection == self.preferences.selectedCollection
    }

    func onPreferencesChanged() {
        guard self.acceptsPassiveLoads else { return }
        if let updated = try? self.preferencesRepository.snapshot(), self.canUpdateBookmark(using: updated), let id = self.state.currentQuoteID {
            self.preferences = updated
            let saved = updated.isQuoteSaved(id)
            if self.state.isCurrentQuoteSaved != saved { self.state.isCurrentQuoteSaved = saved }
            return
        }
        self.beginLoad(selection: self.retainedSelection)
    }

    func onLibraryChanged() {
        guard self.acceptsPassiveLoads else { return }
        self.beginLoad(selection: self.retainedSelection)
    }

    func onOpenQuoteDeepLink(quoteID: UUID?, scriptRaw: String?, modeRaw: String?, collectionRaw: String?) {
        self.defaultScriptAtOpen = nil
        self.presentationScriptOverride = self.parseScript(from: scriptRaw)
        self.presentationCollectionOverride = collectionRaw.flatMap(QuoteCollection.init(rawValue:))
        let mode = self.parseMode(from: modeRaw) ?? .daily
        self.beginLoad(selection: quoteID.map(Selection.focus) ?? self.selection(for: mode), mode: mode)
    }

    func currentQuoteRecord() -> QuoteRecord? {
        self.currentQuoteRecordCache
    }
}

extension QuoteViewModel {
    func moveCurrentQuote(to collection: QuoteCollection) {
        guard let id = self.state.currentQuoteID else { return }
        Task { [self] in
            do {
                _ = try await self.quoteProvider.moveQuote(id: id, to: collection)
                if self.state.currentQuoteID == id { self.showQuote(withID: id) }
            } catch {
                guard self.state.currentQuoteID == id else { return }
                self.retryAction = (id, { [weak self] in self?.moveCurrentQuote(to: collection) })
                self.state.actionErrorMessage = "Could not move this passage. \(error.localizedDescription)"
            }
        }
    }

    var canRetry: Bool { self.retryAction != nil && self.retryAction?.id == self.state.currentQuoteID }

    func retryLastAction() {
        let retry = self.retryAction
        self.dismissActionError()
        guard let retry, self.state.currentQuoteID == retry.id, !self.state.isLoading else { return }
        retry.action()
    }

    func dismissActionError() {
        self.retryAction = nil
        self.state.actionErrorMessage = nil
    }

    func hideCurrentQuote() {
        guard let id = self.state.currentQuoteID else { return }
        Task { await self.archiveQuote(id: id, deleting: false) }
    }

    func deleteQuote(ifCurrent id: UUID) async {
        guard self.state.currentQuoteID == id else { return }
        await self.archiveQuote(id: id, deleting: true)
    }

    // MARK: - Loading

    private enum Selection {
        case daily
        case random
        case retain(UUID)
        case focus(UUID)
    }

    private var needsDailyRefresh: Bool {
        guard let date = self.dailySelectionDate else { return false }
        return !Calendar.current.isDate(date, inSameDayAs: self.now())
    }

    private var retainedSelection: Selection {
        if self.isLibraryDetail, case .retain(let id) = self.desiredSelection { return .focus(id) }
        return self.needsDailyRefresh ? .daily : self.desiredSelection
    }

    private func selection(for mode: WidgetMode) -> Selection {
        mode == .daily ? .daily : .random
    }

    private func beginLoad(selection: Selection, mode: WidgetMode? = nil) {
        switch selection {
        case .daily: self.dailySelectionDate = self.now()
        case .random, .focus: self.dailySelectionDate = nil
        case .retain: break
        }
        self.desiredSelection = selection
        if let mode {
            self.desiredMode = mode
        }
        self.loadGeneration += 1
        let generation = self.loadGeneration
        self.loadTask?.cancel()
        do {
            var preferences = try self.preferencesRepository.snapshot()
            if let original = self.defaultScriptAtOpen, original != preferences.selectedScript {
                self.presentationScriptOverride = nil
            }
            self.defaultScriptAtOpen = preferences.selectedScript
            if let collection = self.presentationCollectionOverride {
                preferences.selectedCollection = collection
            }
            let mode = self.desiredMode
            if self.presentationScriptOverride == preferences.selectedScript { self.presentationScriptOverride = nil }
            let script = self.presentationScriptOverride ?? preferences.selectedScript
            if !self.state.isLoading || self.state.errorMessage != nil {
                var next = self.state
                next.isLoading = true
                next.errorMessage = nil
                self.state = next
            }
            self.loadTask = Task {
                guard !Task.isCancelled else { return }
                await self.load(selection: selection, mode: mode, script: script, preferences: preferences, generation: generation)
            }
        } catch {
            self.state.isLoading = false
            self.state.errorMessage = error.localizedDescription
        }
    }

    private func load(selection: Selection, mode: WidgetMode, script: RunicScript, preferences: UserPreferencesSnapshot, generation: Int) async {
        do {
            let quote = try await self.selectedQuote(selection, collection: preferences.selectedCollection, mode: mode)
            try Task.checkCancellation()
            var next = self.state
            next.currentScript = script
            next.currentFont = preferences.selectedFont.isCompatible(with: script) ? preferences.selectedFont : RunicFontConfiguration.recommendedFont(for: script)
            next.currentTheme = preferences.selectedTheme
            next.currentCollection = preferences.selectedCollection
            next.currentReadingMode = mode
            if !next.currentCollection.contains(quote) { next.currentCollection = quote.collection }
            let presentation = await self.preferredRunicPresentation(for: quote, script: next.currentScript)
            try Task.checkCancellation()
            guard generation == self.loadGeneration, !Task.isCancelled else { return }
            if next.currentCollection != preferences.selectedCollection {
                self.presentationCollectionOverride = next.currentCollection
            }
            self.desiredSelection = .retain(quote.id)
            self.preferences = preferences
            self.currentQuoteRecordCache = quote
            self.state = self.completedState(next, quote: quote, presentation: presentation, preferences: preferences)
        } catch is CancellationError {
            // The replacement request owns loading state.
        } catch {
            guard generation == self.loadGeneration else { return }
            var next = self.state
            next.isLoading = false
            next.errorMessage = error.localizedDescription
            if let error = error as? QuoteViewModelError, case .emptyCollection = error {
                next.currentScript = script
                next.currentFont = preferences.selectedFont.isCompatible(with: script) ? preferences.selectedFont : RunicFontConfiguration.recommendedFont(for: script)
                next.currentReadingMode = mode
                next.isRunicRenderingAvailable = true
                next.runicPresentationSource = .storedTransliteration
                next.currentCollection = preferences.selectedCollection
                next.currentTheme = preferences.selectedTheme
                next.currentQuoteID = nil
                next.latinText = ""
                next.runicText = ""
                next.runicWarnings = []
                next.runicEvidenceTier = nil
                next.runicPrimarySourceLabel = nil
                next.currentTranslation = nil
                next.savedTranslationArtifact = nil
                next.author = ""
                next.quoteSource = nil
                next.isCurrentQuoteSaved = false
                self.currentQuoteRecordCache = nil
            }
            self.state = next
        }
    }

    private func completedState(_ previous: QuoteUiState, quote: QuoteRecord, presentation: ResolvedRunicPresentation, preferences: UserPreferencesSnapshot) -> QuoteUiState {
        var next = previous
        next.latinText = quote.textLatin
        next.author = quote.author
        next.quoteSource = quote.source
        next.runicText = presentation.text
        next.isTemporaryScript = self.presentationScriptOverride != nil
        next.evidenceUnavailable = presentation.evidenceUnavailable
        next.runicWarnings = presentation.warnings
        next.isRunicRenderingAvailable = presentation.isRenderable
        next.currentTranslation = presentation.currentTranslation
        next.savedTranslationArtifact = presentation.savedArtifact
        next.runicPresentationSource = presentation.source
        next.runicEvidenceTier = presentation.evidenceTier
        next.runicPrimarySourceLabel = presentation.primarySourceLabel
        next.currentQuoteID = quote.id
        next.isCurrentQuoteSaved = preferences.isQuoteSaved(quote.id)
        next.errorMessage = nil
        if quote.id != self.state.currentQuoteID { self.retryAction = nil }
        next.actionErrorMessage = quote.id == self.state.currentQuoteID ? self.state.actionErrorMessage : nil
        next.archived = self.state.archived
        next.isLoading = false
        return next
    }

    func clearArchiveFeedback() { self.state.archived = nil }

    private func archiveQuote(id: UUID, deleting: Bool) async {
        do {
            let record = if deleting {
                try await self.quoteProvider.softDeleteQuote(id: id, deletedAt: Date())
            } else {
                try await self.quoteProvider.hideQuote(id: id)
            }
            self.state.archived = record
            if self.state.currentQuoteID == id, !self.isLibraryDetail {
                self.onNextQuoteTapped()
            }
        } catch {
            guard self.state.currentQuoteID == id else { return }
            self.retryAction = (id, { [weak self] in
                Task { await self?.archiveQuote(id: id, deleting: deleting) }
            })
            let action = deleting ? "delete" : "hide"
            self.state.actionErrorMessage = "Could not \(action) this passage. \(error.localizedDescription)"
        }
    }

    private func persistPreferences(_ mutations: [UserPreferencesMutation]) -> Bool {
        do {
            self.preferences = try self.preferencesRepository.apply(mutations)
            return true
        } catch {
            self.retryAction = nil
            self.state.actionErrorMessage = "Failed to save preferences: \(error.localizedDescription)"
            return false
        }
    }
}

private extension QuoteViewModel {
    private func parseScript(from rawValue: String?) -> RunicScript? {
        guard let rawValue else { return nil }
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)

        if let script = RunicScript(rawValue: normalized) {
            return script
        }

        return RunicScript.allCases.first {
            $0.rawValue.caseInsensitiveCompare(normalized) == .orderedSame
        }
    }

    private func parseMode(from rawValue: String?) -> WidgetMode? {
        guard let rawValue else { return nil }
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)

        if let mode = WidgetMode(rawValue: normalized) {
            return mode
        }

        return WidgetMode.allCases.first {
            $0.rawValue.caseInsensitiveCompare(normalized) == .orderedSame
        }
    }

    private func selectedQuote(_ selection: Selection, collection: QuoteCollection, mode: WidgetMode) async throws -> QuoteRecord {
        switch selection {
        case .focus(let id):
            guard let quote = try await self.quoteProvider.quote(id: id), !quote.isHidden, !quote.isDeleted else {
                throw QuoteRepositoryError.quoteNotFound
            }
            return quote
        case .retain(let id):
            if let quote = try await self.quoteProvider.quote(id: id), !quote.isHidden, !quote.isDeleted, collection.contains(quote) {
                return quote
            }
        case .daily, .random: break
        }
        let candidate = try await self.quoteProvider.readingQuote(
            in: collection, mode: mode, date: self.dailySelectionDate ?? self.now(), avoiding: self.state.currentQuoteID,
        )
        guard let candidate else { throw QuoteViewModelError.emptyCollection(collection) }
        return candidate
    }
}

enum QuoteViewModelError: LocalizedError {
    case emptyCollection(QuoteCollection)

    var errorDescription: String? {
        switch self {
        case .emptyCollection(let collection):
            "No quotes available in the \(collection.displayName) collection."
        }
    }
}

// MARK: - Preview Helper

extension QuoteViewModel {
    /// Create a view model for SwiftUI previews
    static func preview() -> QuoteViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        let preferencesRepository = SwiftDataUserPreferencesRepository(modelContext: container.mainContext)
        return QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: container),
            translationProvider: TranslationProvider(modelContainer: container),
            preferencesRepository: preferencesRepository,
        )
    }
}
