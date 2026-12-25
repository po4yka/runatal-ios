//
//  MainTabView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Combine
import SwiftUI

struct MainTabView: View {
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
        .environmentObject(self.root.savedQuotesViewModel)
        .sheet(isPresented: self.$navigation.showsSettings) {
            NavigationStack { self.features.settings.view() }
                .environmentObject(self.root.readingAppearanceController)
        }
        .environment(\.readerActions, self.features)
    }

    @ViewBuilder
    private func destination(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            self.features.reader.view()
        case .search:
            self.features.search.view(
                createEditQuoteViewBuilder: self.root.createEditQuoteViewBuilder,
                archiveViewBuilder: self.root.archiveViewBuilder,
            )
            .environmentObject(self.features.searchCoordinator)
            .navigationDestination(for: LibraryPassage.self) { passage in
                self.features.reader.view(passageID: passage.id)
            }
        case .studio:
            self.root.translationViewBuilder.makeView()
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
    let searchCoordinator: AppSearchCoordinator

    init(root: AppRootComponent, navigation: QuoteNavigationCoordinator) {
        self.navigation = navigation
        self.reader = root.quoteFeatureComponent
        self.search = root.searchFeatureComponent
        self.settings = root.settingsFeatureComponent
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
