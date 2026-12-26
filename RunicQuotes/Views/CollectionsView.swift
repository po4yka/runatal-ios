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
    @Query(filter: #Predicate<Quote> { !$0.isSoftDeleted && !$0.isHidden && $0.catalogAlias == nil }, sort: \Quote.createdAt)
    private var quotes: [Quote]

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    var body: some View {
        List {
            NavigationLink(value: LibraryDestination.packs) {
                Label("Quote Packs", systemImage: "books.vertical")
                    .font(.headline)
                    .padding(.vertical, DesignTokens.Spacing.xs)
            }
            .accessibilityIdentifier("quote_packs_link")
            .listRowBackground(Color.clear)

            ForEach(QuoteCollection.allCases) { collection in
                let contents = self.quotes.filter { collection == .all || $0.collection == collection }
                NavigationLink(value: LibraryDestination.collection(collection)) {
                    CollectionShelfRow(
                        palette: self.palette,
                        title: collection.displayName,
                        count: contents.count,
                        excerpt: contents.first?.textLatin,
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
    @Query(filter: #Predicate<Quote> { !$0.isSoftDeleted && !$0.isHidden && $0.catalogAlias == nil }, sort: \Quote.createdAt)
    private var quotes: [Quote]
    @Query private var receipts: [QuoteSeedReceipt]
    let shelf: Shelf

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private var contents: [QuoteRecord] {
        let visible: [Quote]
        switch self.shelf {
        case .collection(let collection):
            visible = self.quotes.filter { collection == .all || $0.collection == collection }
        case .pack(let pack):
            let identities = Dictionary(uniqueKeysWithValues: self.receipts.map { ($0.seedID, $0) })
            let byID = Dictionary(uniqueKeysWithValues: self.quotes.map { ($0.id, $0) })
            visible = pack.quotes.compactMap { entry in
                guard let id = identities["pack:\(pack.id):\(entry.id)"]?.quoteID else { return nil }
                return byID[id]
            }
        }
        return visible.map(QuoteRecord.init(from:))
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
