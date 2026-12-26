//
//  ArchiveViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Combine
import Foundation

// MARK: - Archive Filter

/// Filter tabs for the archive view.
enum ArchiveFilter: String, Codable, CaseIterable, Identifiable {
    case all
    case hidden
    case deleted

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .all: "All"
        case .hidden: "Hidden"
        case .deleted: "Deleted"
        }
    }
}

// MARK: - Archived Quote Item

/// ViewModel for the archive screen displaying hidden and soft-deleted quotes.
@MainActor
final class ArchiveViewModel: ObservableObject {
    // MARK: - State

    struct State {
        var archivedQuotes: [QuoteRecord] = []
        var selectedFilter: ArchiveFilter = .all
        var isLoading: Bool = false
        var errorMessage: String?
        var pendingActionIDs: Set<UUID> = []
    }

    @Published private(set) var state = State()

    // MARK: - Dependencies

    private let quoteProvider: QuoteProvider
    private var loadGeneration = 0

    // MARK: - Computed Properties

    /// Quotes matching the currently selected filter tab.
    var filteredQuotes: [QuoteRecord] {
        switch self.state.selectedFilter {
        case .all:
            self.state.archivedQuotes
        case .hidden:
            self.state.archivedQuotes.filter { $0.isHidden && !$0.isDeleted }
        case .deleted:
            self.state.archivedQuotes.filter { $0.isDeleted }
        }
    }

    /// Human-readable count label for the current filter.
    var countLabel: String {
        let count = self.filteredQuotes.count
        switch self.state.selectedFilter {
        case .all:
            return "\(count) archived item\(count == 1 ? "" : "s")"
        case .hidden:
            return "\(count) hidden quote\(count == 1 ? "" : "s")"
        case .deleted:
            return "\(count) deleted quote\(count == 1 ? "" : "s")"
        }
    }

    /// Whether there are any archived quotes at all (regardless of filter).
    var hasArchivedQuotes: Bool {
        !self.state.archivedQuotes.isEmpty
    }

    // MARK: - Initialization

    init(quoteProvider: QuoteProvider) {
        self.quoteProvider = quoteProvider
    }

    // MARK: - Public API

    /// Load archived quotes when the view appears.
    func onAppear() {
        self.state.isLoading = true
        self.state.errorMessage = nil
        self.loadGeneration += 1
        let generation = self.loadGeneration
        Task { await self.loadArchivedQuotes(generation: generation) }
    }

    /// Switch the active filter tab.
    func updateFilter(_ filter: ArchiveFilter) {
        self.state.selectedFilter = filter
    }

    /// Restore a soft-deleted quote back to the main library.
    func restoreQuote(_ id: UUID) async -> Bool {
        await self.performAction(id: id)
    }

    func unhideQuote(_ id: UUID) async -> Bool {
        await self.restoreQuote(id)
    }

    func eraseQuote(_ confirmed: QuoteRecord) async -> Bool {
        guard confirmed.isDeleted, self.state.archivedQuotes.contains(confirmed) else { return false }
        return await self.performAction(id: confirmed.id, erasing: confirmed)
    }

    private func performAction(id: UUID, erasing: QuoteRecord? = nil) async -> Bool {
        guard !self.state.pendingActionIDs.contains(id) else { return false }
        self.state.pendingActionIDs.insert(id)
        self.state.errorMessage = nil
        defer { self.state.pendingActionIDs.remove(id) }
        do {
            if let erasing {
                try await self.quoteProvider.eraseQuote(erasing)
            } else {
                guard let original = self.state.archivedQuotes.first(where: { $0.id == id }) else { return false }
                _ = try await self.quoteProvider.restoreQuote(id: id, original: original)
            }
            self.loadGeneration += 1
            self.state.archivedQuotes.removeAll { $0.id == id }
            self.state.isLoading = false
            return true
        } catch {
            self.state.errorMessage = "Failed to update archive: \(error.userMessage)"
            return false
        }
    }

    // MARK: - Private Methods

    private func loadArchivedQuotes(generation: Int) async {
        do {
            let quotes = try await self.quoteProvider.archivedQuotes()
            guard generation == self.loadGeneration else { return }
            self.state.archivedQuotes = quotes.sorted { ($0.deletedAt ?? .distantFuture) < ($1.deletedAt ?? .distantFuture) }
            self.state.isLoading = false
        } catch {
            guard generation == self.loadGeneration else { return }
            self.state.errorMessage = "Failed to load archived quotes: \(error.userMessage)"
            self.state.isLoading = false
        }
    }
}

// MARK: - Preview Helper

extension ArchiveViewModel {
    /// Create a view model for SwiftUI previews.
    static func preview() -> ArchiveViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return ArchiveViewModel(quoteProvider: QuoteProvider(modelContainer: container))
    }
}
