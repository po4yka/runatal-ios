//
//  MainTabView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Combine
import SwiftUI

struct MainTabView: View {
    @State private var undoError: String?
    @ObservedObject private var navigation: QuoteNavigationCoordinator
    @StateObject private var features: WindowFeatures
    private let root: AppRootComponent

    init(root: AppRootComponent, navigation: QuoteNavigationCoordinator) {
        self.root = root
        self.navigation = navigation
        _features = StateObject(wrappedValue: WindowFeatures(root: root, navigation: navigation))
    }

    var body: some View {
        TabView(selection: self.$navigation.selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    NavigationStack {
                        self.destination(tab)
                    }
                }
                .accessibilityIdentifier(tab.accessibilityID)
            }
        }
        .tabBarMinimizeBehavior(.never)
        .tabViewBottomAccessory(isEnabled: self.navigation.recentlyArchived != nil) {
            if let record = self.navigation.recentlyArchived {
                self.archiveAccessory(record)
            }
        }
        .task(id: self.navigation.recentlyArchived) {
            guard self.navigation.recentlyArchived != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self.navigation.recentlyArchived = nil
        }
        .alert("Could not restore passage", item: self.$undoError) { _ in Button("OK", role: .cancel) {} } message: { Text($0) }
        .environmentObject(self.root.savedQuotesViewModel)
        .sheet(isPresented: self.$navigation.showsSettings) {
            NavigationStack { self.features.settings.view() }
                .environmentObject(self.root.readingAppearanceController)
        }
        .environment(\.readerActions, self.features)
    }

    func undoArchive(_ record: QuoteRecord) -> String? {
        do {
            _ = try self.root.quoteRepository.restoreQuote(id: record.id, original: record)
            self.navigation.recentlyArchived = nil
            return nil
        } catch {
            return error.userMessage
        }
    }

    private func archiveAccessory(_ record: QuoteRecord) -> some View {
        let status = record.isDeleted ? "Moved to Archive" : "Passage hidden"
        return Button {
            self.undoError = self.undoArchive(record)
        } label: {
            ViewThatFits {
                HStack {
                    Text(status).fixedSize()
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    Text("Undo").bold().fixedSize()
                }
                Text("Undo")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Undo")
        .accessibilityValue(status)
        .accessibilityIdentifier("archive_undo")
        .accessibilityShowsLargeContentViewer()
    }

    @ViewBuilder
    private func destination(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            self.features.reader.view()
        case .search:
            self.features.search.view(
                createEditQuoteViewBuilder: self.features.createEditQuoteViewBuilder,
                archiveViewBuilder: self.features.archiveViewBuilder,
            )
            .environmentObject(self.features.searchCoordinator)
            .navigationDestination(for: LibraryPassage.self) { passage in
                self.features.reader.view(passageID: passage.id)
            }
        case .studio:
            self.features.translationViewBuilder.makeView()
        case .runes:
            RuneReferenceView()
        }
    }
}

/// Keep the components that cache screen models for the lifetime of a window.
/// The database, preferences and widget refresh coordinator stay at app scope.
@MainActor
private final class WindowFeatures: ObservableObject, ReaderActions {
    private let navigation: QuoteNavigationCoordinator
    let reader: QuoteFeatureComponent
    let search: SearchFeatureComponent
    let settings: SettingsFeatureComponent
    let createEditQuoteViewBuilder: CreateEditQuoteViewBuilder
    let translationViewBuilder: TranslationViewBuilder
    let archiveViewBuilder: ArchiveViewBuilder
    let searchCoordinator: AppSearchCoordinator

    init(root: AppRootComponent, navigation: QuoteNavigationCoordinator) {
        self.navigation = navigation
        self.reader = root.quoteFeatureComponent
        self.search = root.searchFeatureComponent
        self.settings = root.settingsFeatureComponent
        self.createEditQuoteViewBuilder = root.createEditQuoteViewBuilder
        self.translationViewBuilder = root.translationViewBuilder
        self.archiveViewBuilder = root.archiveViewBuilder
        self.searchCoordinator = AppSearchCoordinator(query: Self.initialQuery)
    }

    func openSettings() {
        self.navigation.showsSettings = true
    }

    func read(_ collection: QuoteCollection) {
        self.reader.viewModel.onCollectionChanged(collection)
        self.navigation.showReader()
    }

    private static var initialQuery: String {
        #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if environment["UI_TESTING"] == "1" { return environment["UI_TEST_SEARCH_QUERY"] ?? "" }
        #endif
        return ""
    }
}
