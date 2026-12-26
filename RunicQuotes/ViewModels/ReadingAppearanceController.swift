//
//  ReadingAppearanceController.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation

@MainActor
final class ReadingAppearanceController: ObservableObject {
    private struct State {
        var script: RunicScript = .elder
        var font: RunicFont = .noto
        var example: QuoteRecord?
        var presentation: ResolvedRunicPresentation?
        var collection: QuoteCollection = .all
        var includesPersonal = false
        var errorMessage: String?
    }

    @Published private var state = State()
    var script: RunicScript {
        self.state.script
    }

    var font: RunicFont {
        self.state.font
    }

    func example(in collection: QuoteCollection, includesPersonal: Bool) -> QuoteRecord? {
        guard self.state.collection == collection, self.state.includesPersonal == includesPersonal else { return nil }
        return self.state.example
    }

    private let repository: any UserPreferencesRepository
    private let quotes: any ReadingLibraryProviding
    private let translations: any ReadingTranslationsProviding
    private var observation: AnyCancellable?
    private var loadTask: Task<Void, Never>?
    private var needsRefresh = false
    private var activePreviews = Set<UUID>()

    init(repository: any UserPreferencesRepository, quotes: any ReadingLibraryProviding, translations: any ReadingTranslationsProviding) {
        self.repository = repository
        self.quotes = quotes
        self.translations = translations
    }

    /// Settings can open in several windows. Only visible previews need database updates.
    func showPreview(_ id: UUID) {
        guard self.activePreviews.insert(id).inserted, self.activePreviews.count == 1 else { return }
        self.refresh()
        self.observation = NotificationCenter.default.publisher(for: .preferencesDidChange)
            .filter { @Sendable note in note.userInfo?["affectsWidget"] as? Bool != false }
            .merge(with: NotificationCenter.default.publisher(for: .libraryDidChange))
            .merge(with: NotificationCenter.default.publisher(for: .translationCacheUpdated))
            .receive(on: RunLoop.main)
            .throttle(for: .milliseconds(150), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in Task { @MainActor in self?.refresh() } }
    }

    func hidePreview(_ id: UUID) {
        guard self.activePreviews.remove(id) != nil, self.activePreviews.isEmpty else { return }
        self.observation = nil
        self.needsRefresh = false
        self.loadTask?.cancel()
        self.state = State()
    }

    func presentation(for quote: QuoteRecord) -> ResolvedRunicPresentation {
        if self.state.errorMessage == nil, self.state.example == quote, let presentation = self.state.presentation {
            return presentation
        }
        var fallback = RunicPresentationResolver.resolve(RunicPresentationInput(quote: quote, script: self.script), currentCache: nil)
        if self.state.errorMessage != nil {
            fallback.warnings.append("Current translation evidence could not be loaded.")
        }
        return fallback
    }

    private func refresh() {
        guard !self.activePreviews.isEmpty else { return }
        guard self.loadTask == nil else { self.needsRefresh = true; return }
        self.loadTask = Task { [self] in
            defer {
                self.loadTask = nil
                if self.needsRefresh {
                    self.needsRefresh = false
                    Task { @MainActor [weak self] in self?.refresh() }
                }
            }
            do {
                try Task.checkCancellation()
                let preferences = try self.repository.snapshot()
                let example = try await self.quotes.previewQuote(in: preferences.selectedCollection, includesPersonal: preferences.widgetIncludesPersonal)
                try Task.checkCancellation()
                let cached = try await self.translations.latestTranslations(for: example.map { [$0.id] } ?? [], script: preferences.selectedScript)
                try Task.checkCancellation()
                let current = try self.repository.snapshot()
                guard current.selectedScript == preferences.selectedScript, current.selectedFont == preferences.selectedFont,
                      current.selectedCollection == preferences.selectedCollection, current.widgetIncludesPersonal == preferences.widgetIncludesPersonal
                else {
                    self.needsRefresh = true
                    return
                }
                var next = State()
                next.script = preferences.selectedScript
                next.font = preferences.selectedFont.isCompatible(with: next.script) ? preferences.selectedFont : RunicFontConfiguration.recommendedFont(for: next.script)
                next.example = example
                next.collection = preferences.selectedCollection
                next.includesPersonal = preferences.widgetIncludesPersonal
                next.presentation = example.map {
                    RunicPresentationResolver.resolve(RunicPresentationInput(quote: $0, script: next.script), currentCache: cached[$0.id])
                }
                self.state = next
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.state.example = nil
                self.state.errorMessage = error.localizedDescription
            }
        }
    }

    static func preview() -> ReadingAppearanceController {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return ReadingAppearanceController(
            repository: PreviewUserPreferencesRepository.shared,
            quotes: QuoteProvider(modelContainer: container),
            translations: TranslationProvider(modelContainer: container),
        )
    }
}
