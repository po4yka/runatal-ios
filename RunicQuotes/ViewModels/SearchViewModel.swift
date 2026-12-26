//
//  SearchViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Combine
import Foundation
import SwiftUI

/// ViewModel for the search screen, decoupling search/filter logic from SwiftData.
@MainActor
final class SearchViewModel: ObservableObject {
    // MARK: - State

    struct State {
        var filteredQuotes: [LibraryQuote] = []
        var isSearchActive: Bool = false
        var searchText: String = ""
        var selectedCollection: QuoteCollection?
        var isLoading: Bool = false
        var errorMessage: String?
    }

    @Published private(set) var state = State()

    // MARK: - Dependencies

    private let quoteProvider: QuoteProvider
    private var cachedQuotes: [LibraryQuote] = []
    private var loadTask: Task<Void, Never>?
    private var filterTask: Task<Void, Never>?
    private var requestedText = ""
    private var requestedCollection: QuoteCollection?

    // MARK: - Initialization

    init(quoteProvider: QuoteProvider) {
        self.quoteProvider = quoteProvider
    }

    func onAppear() {
        self.loadTask?.cancel()
        self.filterTask?.cancel()
        var loading = self.state
        loading.isLoading = true
        loading.errorMessage = nil
        self.state = loading
        self.loadTask = Task { [weak self, quoteProvider] in
            do {
                let quotes = try await quoteProvider.libraryQuotes()
                guard let self, !Task.isCancelled else { return }
                self.cachedQuotes = quotes
                self.loadTask = nil
                self.publishResults()
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.loadTask = nil
                self.cachedQuotes = []
                self.state = self.requestState(error: error.localizedDescription)
            }
        }
    }

    func onDisappear() {
        self.loadTask?.cancel()
        self.loadTask = nil
        self.filterTask?.cancel()
        self.filterTask = nil
    }

    func updateSearchText(_ text: String) {
        guard text != self.requestedText else { return }
        self.requestedText = text
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { self.requestedCollection = nil }
        self.publishResults()
    }

    func updateSelectedCollection(_ collection: QuoteCollection?) {
        self.requestedCollection = self.requestedCollection == collection ? nil : collection
        self.publishResults()
    }

    func installPack(_ id: String) async throws -> Int {
        try await self.quoteProvider.installPack(id)
    }

    func clearSearch() {
        self.updateSearchText("")
    }

    private func requestState(error: String? = nil) -> State {
        State(
            isSearchActive: !self.requestedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            searchText: self.requestedText,
            selectedCollection: self.requestedCollection,
            errorMessage: error,
        )
    }

    /// A reload consumes the latest query. A cancelled search cannot publish stale rows.
    private func publishResults() {
        guard self.loadTask == nil else { return }
        self.filterTask?.cancel()
        var next = self.requestState(error: self.state.errorMessage)
        guard next.isSearchActive, !self.cachedQuotes.isEmpty else {
            next.filteredQuotes = self.cachedQuotes
            self.state = next
            return
        }
        let query = next.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let collection = next.selectedCollection ?? .all
        self.filterTask = Task { [weak self, cachedQuotes] in
            guard let rows = try? await Self.matches(in: cachedQuotes, query: query, collection: collection), !Task.isCancelled else { return }
            next.filteredQuotes = rows
            self?.state = next
        }
    }

    @concurrent
    private static func matches(in quotes: [LibraryQuote], query: String, collection: QuoteCollection) async throws -> [LibraryQuote] {
        try quotes.filter { quote in
            try Task.checkCancellation()
            return (collection == .all || collection == quote.collection)
                && (quote.textLatin.localizedStandardContains(query) || quote.author.localizedStandardContains(query))
        }
    }
}

// MARK: - Preview Helper

extension SearchViewModel {
    /// Create a view model for SwiftUI previews
    static func preview() -> SearchViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return SearchViewModel(quoteProvider: QuoteProvider(modelContainer: container))
    }
}
