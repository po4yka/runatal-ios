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
        var filteredQuotes: [QuoteRecord] = []
        var isSearchActive: Bool = false
        var searchText: String = ""
        var selectedCollection: QuoteCollection?
        var isLoading: Bool = false
        var errorMessage: String?
    }

    @Published private(set) var state = State()

    // MARK: - Dependencies

    private let quoteProvider: QuoteProvider
    private var cachedQuotes: [QuoteRecord] = []
    private var loadTask: Task<Void, Never>?

    // MARK: - Initialization

    init(quoteProvider: QuoteProvider) {
        self.quoteProvider = quoteProvider
    }

    /// Load all visible quotes into cache when the view appears.
    func onAppear() {
        self.loadTask?.cancel()
        var loading = self.state
        loading.isLoading = true
        loading.errorMessage = nil
        self.state = loading
        self.loadTask = Task { [weak self, quoteProvider] in
            do {
                try Task.checkCancellation()
                let quotes = try await quoteProvider.allQuotes()
                guard let self, !Task.isCancelled else { return }
                self.cachedQuotes = quotes
                var loaded = self.state
                loaded.isLoading = false
                self.publish(loaded)
            } catch {
                guard let self, !Task.isCancelled else { return }
                var failed = self.state
                failed.errorMessage = error.localizedDescription
                failed.isLoading = false
                self.state = failed
            }
        }
    }

    /// Publish the search controls and their results in one change.
    func updateSearchText(_ text: String) {
        guard text != self.state.searchText else { return }
        var next = self.state
        next.searchText = text
        next.isSearchActive = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !next.isSearchActive { next.selectedCollection = nil }
        self.publish(next)
    }

    func updateSelectedCollection(_ collection: QuoteCollection?) {
        var next = self.state
        next.selectedCollection = next.selectedCollection == collection ? nil : collection
        self.publish(next)
    }

    func clearSearch() {
        var next = self.state
        next.searchText = ""
        next.selectedCollection = nil
        next.isSearchActive = false
        self.publish(next)
    }

    private func publish(_ next: State) {
        var next = next
        if next.isSearchActive {
            let query = next.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let collection = next.selectedCollection ?? .all
            next.filteredQuotes = self.cachedQuotes.filter { quote in
                collection.contains(quote) && (quote.textLatin.localizedStandardContains(query)
                    || quote.author.localizedStandardContains(query))
            }
        } else {
            next.filteredQuotes = self.cachedQuotes
        }
        self.state = next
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
