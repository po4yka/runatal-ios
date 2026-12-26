//
//  CollectionsView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftData
import SwiftUI
import TipKit

struct CollectionsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Query(QuoteQueries.libraryDescriptor()) private var quotes: [Quote]

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private struct Summary {
        var count = 0
        var excerpt: String?
    }

    private var summaries: [QuoteCollection: Summary] {
        var result: [QuoteCollection: Summary] = [.all: Summary(count: self.quotes.count, excerpt: self.quotes.first?.textLatin)]
        for quote in self.quotes {
            let collection = quote.collection
            guard collection != .all else { continue }
            if result[collection] == nil { result[collection] = Summary(excerpt: quote.textLatin) }
            result[collection]?.count += 1
        }
        return result
    }

    var body: some View {
        let summaries = self.summaries
        List {
            NavigationLink(value: LibraryDestination.packs) {
                Label("Quote Packs", systemImage: "books.vertical")
                    .font(.headline)
                    .padding(.vertical, DesignTokens.Spacing.xs)
            }
            .accessibilityIdentifier("quote_packs_link")
            .listRowBackground(Color.clear)

            ForEach(QuoteCollection.allCases) { collection in
                let contents = summaries[collection] ?? Summary()
                NavigationLink(value: LibraryDestination.collection(collection)) {
                    CollectionShelfRow(
                        palette: self.palette,
                        title: collection.displayName,
                        count: contents.count,
                        excerpt: contents.excerpt,
                    )
                }
                .accessibilityIdentifier("collection_\(collection.rawValue)")
            }
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(self.palette.separator)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(self.palette.background)
        .navigationTitle("Collections")
    }
}

/// Read from the visible records, so hidden and erased quotes stay out of installed packs.
struct LibraryShelfView: View {
    @Environment(\.readerActions) private var readerActions

    enum Shelf {
        case collection(QuoteCollection)
        case pack(QuotePack)

        var title: String {
            switch self {
            case .collection(let collection): collection.displayName
            case .pack(let pack): pack.title
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController
    @Query private var quotes: [Quote]
    @Query private var receipts: [QuoteSeedReceipt]
    let shelf: Shelf

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    init(shelf: Shelf) {
        self.shelf = shelf
        switch shelf {
        case .collection(let collection):
            self._quotes = Query(QuoteQueries.libraryDescriptor(in: collection))
            self._receipts = Query(filter: #Predicate<QuoteSeedReceipt> { _ in false })
        case .pack(let pack):
            let seeds = pack.quotes.map { "pack:\(pack.id):\($0.id)" }
            self._quotes = Query(QuoteQueries.libraryDescriptor())
            self._receipts = Query(filter: #Predicate<QuoteSeedReceipt> { seeds.contains($0.seedID) })
        }
    }

    private var contents: [LibraryQuote] {
        guard case .pack(let pack) = self.shelf else { return self.quotes.compactMap(LibraryQuote.init(from:)) }
        let identities = Dictionary(uniqueKeysWithValues: self.receipts.map { ($0.seedID, $0) })
        let wanted = Set(self.receipts.compactMap(\.quoteID))
        var byID: [UUID: LibraryQuote] = [:]
        for quote in self.quotes where wanted.contains(quote.id) {
            byID[quote.id] = LibraryQuote(from: quote)
        }
        return pack.quotes.compactMap { entry in
            guard let id = identities["pack:\(pack.id):\(entry.id)"]?.quoteID else { return nil }
            return byID[id]
        }
    }

    var body: some View {
        let quotes = self.contents
        List {
            if case .collection(let collection) = self.shelf, !quotes.isEmpty {
                Button("Read collection", systemImage: "book") {
                    self.read(collection)
                }
                .accessibilityIdentifier("read_collection_button")
                .padding(.vertical, DesignTokens.Spacing.xs)
                .listRowBackground(Color.clear)

                if collection != .all {
                    RunicInlineTip(
                        tip: CollectionsHomeStreamTip(),
                        palette: self.palette,
                        refreshID: self.featureDiscoveryController.refreshID,
                        accessibilityIdentifier: "tip_collections_home_stream",
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }

            SavedView(quotes: quotes, palette: self.palette, emptyMessage: "No visible quotes")
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(self.palette.separator)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(self.palette.background)
        .navigationTitle(self.shelf.title)
    }

    private func read(_ collection: QuoteCollection) {
        if collection != .all {
            FeatureDiscoveryEvents.collectionsSelectedCollection.sendDonation()
            CollectionsHomeStreamTip().invalidate(reason: .actionPerformed)
        }
        self.readerActions?.read(collection)
    }
}

#Preview {
    NavigationStack { CollectionsView() }
        .modelContainer(for: [Quote.self, UserPreferences.self], inMemory: true)
        .environmentObject(FeatureDiscoveryController.preview())
        .environmentObject(SavedQuotesViewModel.preview())
}
