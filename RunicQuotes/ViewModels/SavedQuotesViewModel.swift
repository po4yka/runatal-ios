//
//  SavedQuotesViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Combine
import Foundation

/// Shares bookmark state across search results, collections and installed packs.
@MainActor
final class SavedQuotesViewModel: ObservableObject {
    struct State {
        /// A missing snapshot differs from a successfully loaded, empty set.
        var savedIDs: Set<UUID>?
        var errorMessage: String?
    }

    @Published private(set) var state = State()
    private let preferencesRepository: any UserPreferencesRepository

    init(preferencesRepository: any UserPreferencesRepository) {
        self.preferencesRepository = preferencesRepository
    }

    func refresh() {
        do {
            let snapshot = try self.preferencesRepository.snapshot()
            guard self.state.savedIDs != snapshot.savedQuoteIDs || self.state.errorMessage != nil else { return }
            self.state = State(savedIDs: snapshot.savedQuoteIDs)
        } catch {
            self.state.errorMessage = "Couldn’t load bookmarks. \(error.localizedDescription)"
        }
    }

    func toggleSaved(_ id: UUID) {
        guard self.state.savedIDs != nil else { return }
        do {
            let snapshot = try self.preferencesRepository.apply([.toggleSavedQuote(id)])
            self.state = State(savedIDs: snapshot.savedQuoteIDs)
        } catch {
            self.state.errorMessage = "Couldn’t update the bookmark. \(error.localizedDescription)"
        }
    }

    /// Keep the caller’s search scope and order. A restored quote can regain its bookmark.
    func visibleQuotes(in quotes: [QuoteRecord], savedOnly: Bool) -> [QuoteRecord] {
        quotes.filter { quote in
            !quote.isDeleted && !quote.isHidden && (!savedOnly || self.state.savedIDs?.contains(quote.id) == true)
        }
    }

    static func copyQuoteText(_ quote: QuoteRecord) -> String {
        "\"\(quote.textLatin)\" -- \(quote.author)"
    }

    static func preview() -> SavedQuotesViewModel {
        SavedQuotesViewModel(preferencesRepository: PreviewUserPreferencesRepository.shared)
    }
}
