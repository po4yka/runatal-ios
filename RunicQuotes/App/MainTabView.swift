//
//  MainTabView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

struct MainTabView: View {
    let root: AppRootComponent
    @State private var selectedTab: AppTab = Self.startTab
    @State private var showsSettings = false

    private static var startTab: AppTab {
        #if DEBUG
            if ProcessInfo.processInfo.environment["UI_TESTING"] == "1",
               ProcessInfo.processInfo.environment["UI_TEST_OPEN_TRANSLATION"] == "1" { return .studio }
        #endif
        return .home
    }

    var body: some View {
        TabView(selection: self.$selectedTab) {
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
        .sheet(isPresented: self.$showsSettings) {
            NavigationStack { self.root.settingsFeatureComponent.view() }
                .environmentObject(self.root.readingAppearanceController)
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToTab)) { notification in
            if let collection = notification.userInfo?["collection"] as? QuoteCollection {
                self.root.quoteFeatureComponent.viewModel.onCollectionChanged(collection)
            }
            if let tab = notification.userInfo?["tab"] as? AppTab {
                self.selectedTab = tab
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToQuoteTab)) { _ in
            self.showsSettings = false
            self.selectedTab = .home
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToSettingsTab)) { _ in
            self.showsSettings = true
        }
    }

    @ViewBuilder
    private func destination(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            self.root.quoteFeatureComponent.view()
        case .search:
            self.root.searchFeatureComponent.view(
                createEditQuoteViewBuilder: self.root.createEditQuoteViewBuilder,
                archiveViewBuilder: self.root.archiveViewBuilder,
            )
            .environmentObject(self.root.searchCoordinator)
            .navigationDestination(for: LibraryPassage.self) { passage in
                self.root.quoteFeatureComponent.view(passageID: passage.id)
            }
        case .studio:
            self.root.translationViewBuilder.makeView()
        case .runes:
            RuneReferenceView()
        }
    }
}
