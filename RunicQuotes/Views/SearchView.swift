//
//  SearchView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI
import TipKit

enum LibraryDestination: Hashable {
    case collections
    case archive
    case collection(QuoteCollection)
    case packs
    case pack(QuotePack)
    case installedPack(QuotePack)
}

/// One library for browsing, filtering bookmarks, and searching visible originals.
struct SearchView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var navigationCoordinator: QuoteNavigationCoordinator
    @EnvironmentObject private var searchCoordinator: AppSearchCoordinator
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @StateObject private var viewModel: SearchViewModel
    @State private var savedOnly = false
    @State private var creatingQuote = false
    @State private var isVisible = false

    private let createEditQuoteViewBuilder: CreateEditQuoteViewBuilder
    private let archiveViewBuilder: ArchiveViewBuilder

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    init(
        viewModel: SearchViewModel,
        createEditQuoteViewBuilder: CreateEditQuoteViewBuilder,
        archiveViewBuilder: ArchiveViewBuilder,
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.createEditQuoteViewBuilder = createEditQuoteViewBuilder
        self.archiveViewBuilder = archiveViewBuilder
    }

    var body: some View {
        if self.typeSize.isAccessibilitySize {
            self.library
        } else {
            self.library.searchable(
                text: self.$searchCoordinator.query,
                isPresented: self.$searchCoordinator.isPresented,
                placement: .readingCatalog,
                prompt: "Passage or author",
            )
        }
    }

    private var library: some View {
        List {
            Text("Library")
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .foregroundStyle(self.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if self.typeSize.isAccessibilitySize {
                ReadingSearchField(text: self.$searchCoordinator.query, prompt: "Passage or author", palette: self.palette)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            LibraryFilterPicker(title: "Show quotes", selection: self.$savedOnly) {
                Text("All").tag(false)
                Text("Saved").tag(true)
            }
            .accessibilityIdentifier("saved_tab")
            .padding(.vertical, DesignTokens.Spacing.xxs)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if self.viewModel.state.isSearchActive {
                self.searchFilter
                    .listRowBackground(Color.clear)
            }

            self.results
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(self.palette.separator)
        }
        .listStyle(.plain)
        #if os(iOS)
            .listSectionSpacing(0)
        #endif
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(self.palette.background)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar { self.libraryTools }
            .navigationDestination(for: LibraryDestination.self, destination: self.destination)
            .sheet(isPresented: self.$creatingQuote) {
                NavigationStack {
                    self.createEditQuoteViewBuilder.makeView(mode: .create) { id in
                        self.navigationCoordinator.openQuote(id: id, script: nil, mode: nil, collection: nil)
                    }
                }
            }
            .onAppear {
                self.isVisible = true
                self.viewModel.onAppear()
                self.viewModel.updateSearchText(self.searchCoordinator.query)
            }
            .onDisappear {
                self.isVisible = false
                self.viewModel.onDisappear()
            }
            .onReceive(NotificationCenter.default.publisher(for: .libraryDidChange).receive(on: RunLoop.main)) { _ in
                if self.isVisible { self.viewModel.onAppear() }
            }
            .onChange(of: self.searchCoordinator.query) { _, newValue in
                if self.isVisible { self.viewModel.updateSearchText(newValue) }
            }
    }

    @ToolbarContentBuilder
    private var libraryTools: some ToolbarContent {
        ToolbarItem(placement: .navigation) { ReaderSettingsButton() }
        ToolbarItemGroup(placement: .primaryAction) {
            NavigationLink(value: LibraryDestination.collections) {
                Label("Collections", systemImage: "books.vertical")
            }
            .accessibilityIdentifier("library_collections_button")

            NavigationLink(value: LibraryDestination.archive) {
                Label("Archive", systemImage: "archivebox")
            }
            .accessibilityIdentifier("library_archive_button")

            Button("New Quote", systemImage: "plus") {
                self.creatingQuote = true
            }
            .accessibilityIdentifier("quote_create_menu")
        }
    }

    @ViewBuilder
    private func destination(_ destination: LibraryDestination) -> some View {
        switch destination {
        case .collections:
            CollectionsView()
        case .archive:
            self.archiveViewBuilder.makeView()
        case .collection(let collection):
            LibraryShelfView(shelf: .collection(collection))
        case .packs:
            QuotePacksView()
        case .pack(let pack):
            QuotePackDetailView(pack: pack, installPack: self.viewModel.installPack)
        case .installedPack(let pack):
            LibraryShelfView(shelf: .pack(pack))
        }
    }

    private var searchFilter: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Picker("Collection", selection: Binding(
                get: { self.viewModel.state.selectedCollection ?? .all },
                set: { collection in
                    let selection = collection == .all ? nil : collection
                    guard selection != self.viewModel.state.selectedCollection else { return }
                    self.viewModel.updateSelectedCollection(selection)
                    guard selection != nil else { return }
                    FeatureDiscoveryEvents.searchSelectedCollectionFilter.sendDonation()
                    SearchCollectionFilterTip().invalidate(reason: .actionPerformed)
                },
            )) {
                ForEach(QuoteCollection.allCases) { collection in
                    Text(collection.displayName).tag(collection)
                }
            }
            .pickerStyle(.menu)
            .accessibilityValue((self.viewModel.state.selectedCollection ?? .all).displayName)
            .accessibilityIdentifier("library_collection_filter")

            if !self.viewModel.state.filteredQuotes.isEmpty {
                RunicInlineTip(
                    tip: SearchCollectionFilterTip(),
                    palette: self.palette,
                    refreshID: self.featureDiscoveryController.refreshID,
                    accessibilityIdentifier: "tip_search_collection_filter",
                )
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        if let error = self.viewModel.state.errorMessage {
            ContentUnavailableView {
                Label("Couldn’t load the library", systemImage: "books.vertical")
            } description: {
                Text(error)
            } actions: {
                Button("Try again", action: self.viewModel.onAppear)
                    .buttonStyle(.bordered)
            }
        } else if self.viewModel.state.isLoading, self.viewModel.state.filteredQuotes.isEmpty {
            ProgressView("Loading quotes")
        } else {
            SavedView(
                quotes: self.viewModel.state.filteredQuotes,
                palette: self.palette,
                savedOnly: self.savedOnly,
                searchText: self.viewModel.state.searchText.trimmingCharacters(in: .whitespacesAndNewlines),
                emptyMessage: "No quotes in the library",
                createQuote: { self.creatingQuote = true },
                includeUnsaved: { self.savedOnly = false },
                resetFilters: {
                    self.savedOnly = false
                    self.searchCoordinator.clear()
                    self.viewModel.clearSearch()
                },
            )
        }
    }
}

#Preview {
    NavigationStack {
        SearchView(
            viewModel: SearchViewModel.preview(),
            createEditQuoteViewBuilder: CreateEditQuoteViewBuilder { mode, handler in
                CreateEditQuoteView(viewModel: .preview(mode: mode), mode: mode, onSaved: handler)
            },
            archiveViewBuilder: ArchiveViewBuilder { ArchiveView(viewModel: .preview()) },
        )
    }
    .modelContainer(for: [Quote.self, UserPreferences.self], inMemory: true)
    .environmentObject(FeatureDiscoveryController.preview())
    .environmentObject(SavedQuotesViewModel.preview())
    .environmentObject(QuoteNavigationCoordinator.preview())
    .environmentObject(AppSearchCoordinator())
}
