//
//  QuotePacksView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

struct QuotePacksView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.userPreferencesRepository) private var preferences
    @State private var packs: [QuotePack]?
    @State private var installedIDs: Set<String> = []
    @State private var errorMessage: String?
    @State private var searchText = ""

    private let loadCatalog: () throws -> [QuotePack]

    init(loadCatalog: @escaping () throws -> [QuotePack] = QuotePack.loadCatalog) {
        self.loadCatalog = loadCatalog
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    var body: some View {
        if self.typeSize.isAccessibilitySize {
            self.packList
        } else {
            self.packList.searchable(text: self.$searchText, placement: .readingCatalog, prompt: "Search packs")
        }
    }

    private var packList: some View {
        List {
            if self.typeSize.isAccessibilitySize {
                ReadingSearchField(text: self.$searchText, prompt: "Search packs", palette: self.palette)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn’t load quote packs", systemImage: "books.vertical")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try again", action: self.load).buttonStyle(.bordered)
                }
                .listRowBackground(Color.clear)
            } else if let packs {
                self.catalog(packs)
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(self.palette.separator)
            } else {
                ProgressView("Loading quote packs")
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(self.palette.background)
        .navigationTitle("Quote Packs")
        .onAppear(perform: self.load)
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
            self.load()
        }
    }

    @ViewBuilder
    private func catalog(_ packs: [QuotePack]) -> some View {
        let query = self.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = packs.filter { query.isEmpty || $0.title.localizedStandardContains(query) || $0.subtitle.localizedStandardContains(query) }
        if packs.isEmpty {
            ContentUnavailableView("No quote packs available", systemImage: "books.vertical")
        } else if matches.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            ForEach(matches) { pack in
                NavigationLink(value: LibraryDestination.pack(pack)) {
                    CollectionShelfRow(
                        palette: self.palette,
                        title: pack.title,
                        count: pack.quoteCount,
                        excerpt: pack.subtitle,
                        installed: self.installedIDs.contains(pack.id),
                    )
                }
                .accessibilityIdentifier("pack_\(pack.id)")
            }
        }
    }

    private func load() {
        do {
            if self.packs == nil { self.packs = try self.loadCatalog() }
            self.installedIDs = try self.preferences.snapshot().installedPackIDs
            self.errorMessage = nil
        } catch {
            self.errorMessage = error.userMessage
        }
    }
}

#Preview {
    NavigationStack { QuotePacksView() }
}
