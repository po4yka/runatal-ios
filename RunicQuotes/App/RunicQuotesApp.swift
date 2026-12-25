//
//  RunicQuotesApp.swift
//  RunicQuotes
//
//  Created by Claude on 30.09.25.
//

import Combine
import os
import SwiftData
import SwiftUI
import UserNotifications

@main
@MainActor
struct RunicQuotesApp: App {
    @StateObject private var library: AppLibrary
    private let featureDiscoveryController: FeatureDiscoveryController

    init() {
        registerProviderFactories()
        let library = AppLibrary()
        _library = StateObject(wrappedValue: library)
        self.featureDiscoveryController = FeatureDiscoveryController()
        self.featureDiscoveryController.configureForLaunch(processInfo: .processInfo)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let root = self.library.root {
                    LibraryView(
                        rootComponent: root,
                        featureDiscoveryController: self.featureDiscoveryController,
                        bootstrapViewModel: root.bootstrapViewModel,
                    )
                } else {
                    ContentUnavailableView {
                        Label("Your library could not be opened", systemImage: "externaldrive.badge.exclamationmark")
                            .accessibilityIdentifier("database_error_banner")
                    } description: {
                        Text("Check that your device is unlocked and has enough free space. Your library is unavailable until it can be opened.")
                    } actions: {
                        Button("Try again", action: self.library.open)
                            .accessibilityIdentifier("database_retry_button")
                    }
                }
            }
            .onOpenURL { self.library.enqueue($0) }
        }
    }
}

/// Keep launch routes while the persistent store is unavailable. Only a real store can mount the library.
@MainActor
private final class AppLibrary: ObservableObject {
    @Published private(set) var root: AppRootComponent?
    private var pendingURLs: [URL] = []
    private lazy var notificationDelegate = DailyReminderNotificationDelegate { [weak self] in
        self?.enqueue(DeepLink.openDailyQuote(script: nil).url)
    }

    #if DEBUG
        private var failFirstOpen = ProcessInfo.processInfo.environment["UI_TESTING"] == "1"
            && ProcessInfo.processInfo.environment["UI_TEST_FAIL_FIRST_OPEN"] == "1"
    #endif

    init() {
        UNUserNotificationCenter.current().delegate = self.notificationDelegate
        self.open()
    }

    func open() {
        guard self.root == nil else { return }
        do {
            #if DEBUG
                if self.failFirstOpen {
                    self.failFirstOpen = false
                    throw ModelContainerError.containerNotAvailable
                }
            #endif
            let root = try AppRootComponent(modelContainer: ModelContainerHelper.createMainContainer())
            _ = root.widgetRefreshCoordinator
            for url in self.pendingURLs { root.bootstrapViewModel.enqueue(url) }
            self.pendingURLs.removeAll()
            self.root = root
        } catch {
            Logger(subsystem: AppConstants.loggingSubsystem, category: "App").error("Failed to open the library: \(error.localizedDescription)")
        }
    }

    func enqueue(_ url: URL) {
        if let root { root.bootstrapViewModel.enqueue(url) } else { self.pendingURLs.append(url) }
    }
}

private struct LibraryView: View {
    private static let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "App")
    let rootComponent: AppRootComponent
    let featureDiscoveryController: FeatureDiscoveryController
    @ObservedObject var bootstrapViewModel: AppBootstrapViewModel
    @AppStorage(AppConstants.onboardingCompletedKey) private var hasCompletedOnboarding = false
    @AppStorage(AppConstants.selectedThemeStorageKey) private var selectedThemeRaw = AppTheme.obsidian.rawValue
    @State private var showOnboarding = false
    @State private var isMainTabMounted = false
    @State private var didFinishBootstrapPresentation = false

    private var shouldSkipOnboarding: Bool {
        #if DEBUG
            ProcessInfo.processInfo.environment["UI_TESTING"] == "1" && ProcessInfo.processInfo.environment["SKIP_ONBOARDING"] == "1"
        #else
            false
        #endif
    }

    private var selectedTheme: AppTheme {
        AppTheme.fromStorage(self.selectedThemeRaw)
    }

    var body: some View {
        ZStack {
            switch self.bootstrapViewModel.phase {
            case .loading:
                ProgressView("Preparing your library").accessibilityIdentifier("library_bootstrap_loading")
            case .ready:
                self.rootComponent.makeMainTabView()
                    .environmentObject(self.rootComponent.readingAppearanceController)
                    .onAppear { self.isMainTabMounted = true; self.openQueuedURLsIfReady() }
                    .onDisappear { self.isMainTabMounted = false }
            case .failed(let message):
                VStack(spacing: DesignTokens.Spacing.md) {
                    Text("Your library could not be prepared")
                    Text(message)
                    Button("Try again") { Task { await self.bootstrapViewModel.prepare() } }
                }.accessibilityIdentifier("library_bootstrap_error")
            }
        }
        .onChange(of: self.bootstrapViewModel.pendingURLs) { _, _ in self.openQueuedURLsIfReady() }
        .onChange(of: self.bootstrapViewModel.phase) { _, phase in
            if phase == .ready {
                self.openQueuedURLsIfReady(); Task { await self.finishBootstrapPresentation() }
            }
        }
        .modelContainer(self.rootComponent.modelContainer)
        .environment(\.userPreferencesRepository, self.rootComponent.preferencesRepository)
        .environment(\.runicTheme, self.selectedTheme)
        .environmentObject(self.featureDiscoveryController)
        .environmentObject(self.rootComponent.dailyReminderViewModel)
        .environmentObject(self.rootComponent.navigationCoordinator)
        .animation(DesignTokens.Motion.themeTransition, value: self.selectedThemeRaw)
        .task { await self.bootstrapViewModel.prepare() }
        .onChange(of: self.hasCompletedOnboarding) { _, hasCompletedOnboarding in
            self.featureDiscoveryController.updateOnboardingCompleted(hasCompletedOnboarding)
        }
        .fullScreenCover(isPresented: self.$showOnboarding) {
            self.rootComponent.makeOnboardingView {
                self.hasCompletedOnboarding = true
                self.featureDiscoveryController.updateOnboardingCompleted(true)
                self.showOnboarding = false
            }
        }
    }

    @MainActor
    private func finishBootstrapPresentation() async {
        guard !self.didFinishBootstrapPresentation else { return }
        self.didFinishBootstrapPresentation = true
        if self.shouldSkipOnboarding {
            self.hasCompletedOnboarding = true; self.showOnboarding = false
        }
        self.featureDiscoveryController.updateOnboardingCompleted(self.hasCompletedOnboarding)
        await self.syncThemeFromPreferences()
        await self.rootComponent.dailyReminderViewModel.onAppear()
        self.showOnboarding = !self.hasCompletedOnboarding
    }

    @MainActor
    private func syncThemeFromPreferences() async {
        do {
            let storedTheme = try rootComponent.preferencesRepository.snapshot().selectedTheme.rawValue
            if self.selectedThemeRaw != storedTheme {
                self.selectedThemeRaw = storedTheme
            }
        } catch {
            Self.logger.error("Failed to sync selected theme: \(error.localizedDescription)")
        }
    }

    // MARK: - Deep Link Handling

    private func openQueuedURLsIfReady() {
        guard self.bootstrapViewModel.phase == .ready, self.isMainTabMounted else { return }
        for url in self.bootstrapViewModel.consumePendingURLs() {
            self.handleDeepLink(url)
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard let link = DeepLink.from(url: url) else { return }
        switch link {
        case .openQuote(let id, let script, let mode, let collection):
            self.rootComponent.navigationCoordinator.openQuote(id: id, script: script, mode: mode, collection: collection)
        case .openDailyQuote(let script):
            self.rootComponent.navigationCoordinator.openQuote(id: nil, script: script, mode: .daily, collection: nil)
        case .nextQuote:
            self.rootComponent.navigationCoordinator.openQuote(id: nil, script: nil, mode: .random, collection: nil)
        case .openSettings: NotificationCenter.default.post(name: .switchToSettingsTab, object: nil)
        case .openApp: NotificationCenter.default.post(name: .switchToQuoteTab, object: nil)
        }
    }

}

/// Main tab view with Home, Collections, Search, Saved, and Settings screens.
struct MainTabView: View {
    @State private var selectedTab: AppTab = .home
    @State private var homePath: [HomeDestination] = []
    @StateObject private var searchCoordinator: AppSearchCoordinator
    @StateObject private var homeAccessoryController: HomeAccessoryController
    private let quoteView: QuoteView
    private let searchView: SearchView
    private let savedView: SavedView
    private let settingsView: SettingsView

    init(
        searchCoordinator: AppSearchCoordinator,
        homeAccessoryController: HomeAccessoryController,
        quoteView: QuoteView,
        searchView: SearchView,
        savedView: SavedView,
        settingsView: SettingsView,
    ) {
        _searchCoordinator = StateObject(wrappedValue: searchCoordinator)
        _homeAccessoryController = StateObject(wrappedValue: homeAccessoryController)
        self.quoteView = quoteView
        self.searchView = searchView
        self.savedView = savedView
        self.settingsView = settingsView
    }

    var body: some View {
        TabView(selection: self.$selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab, role: tab.role) {
                    self.tabContent(for: tab)
                        .environmentObject(self.searchCoordinator)
                        .environmentObject(self.homeAccessoryController)
                }
                .accessibilityIdentifier(tab.accessibilityID)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onReceive(NotificationCenter.default.publisher(for: .switchToTab)) { notification in
            if let tab = notification.userInfo?["tab"] as? AppTab {
                if tab == .home {
                    self.homePath.removeAll()
                }
                self.selectedTab = tab
                self.searchCoordinator.isPresented = tab == .search
            }
            // Forward collection selection if included (e.g. from CollectionsView)
            if let collection = notification.userInfo?["collection"] as? QuoteCollection {
                NotificationCenter.default.post(
                    name: .preferencesDidChange,
                    object: nil,
                    userInfo: ["collection": collection],
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToQuoteTab)) { _ in
            self.homePath.removeAll()
            self.selectedTab = .home
            self.searchCoordinator.isPresented = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToSettingsTab)) { _ in
            self.selectedTab = .settings
        }
        .onChange(of: self.selectedTab) { _, newTab in
            self.searchCoordinator.isPresented = newTab == .search
            if newTab != .home {
                self.homeAccessoryController.hide()
            }
        }
    }

    // MARK: - Tab Content

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            NavigationStack(path: self.$homePath) {
                self.quoteView
                    .navigationDestination(for: HomeDestination.self) { destination in
                        switch destination {
                        case .notifications: NotificationCenterView()
                        }
                    }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if self.homeAccessoryController.isVisible {
                    self.homeAccessory
                }
            }
        case .collections:
            NavigationStack { CollectionsView() }
        case .search:
            // Keep the search field in this tab. On the TabView, its presentation state rebuilds all tabs in a loop on iOS 27.3.
            NavigationStack { self.searchView }
                .searchable(
                    text: self.$searchCoordinator.query,
                    isPresented: self.$searchCoordinator.isPresented,
                    prompt: "Quotes, authors, themes...",
                )
        case .saved:
            NavigationStack { self.savedView }
        case .settings:
            NavigationStack { self.settingsView }
        }
    }

    private var homeAccessory: some View {
        HomeBottomAccessoryView {
            NotificationCenter.default.post(name: .loadNextQuote, object: nil)
        }
        .environmentObject(self.homeAccessoryController)
    }
}

// MARK: - Preview

#Preview {
    MainTabView(
        searchCoordinator: AppSearchCoordinator(),
        homeAccessoryController: HomeAccessoryController(),
        quoteView: QuoteView(
            viewModel: QuoteViewModel.preview(),
            createEditQuoteViewBuilder: CreateEditQuoteViewBuilder { mode, onSaved in
                CreateEditQuoteView(
                    viewModel: CreateEditQuoteViewModel.preview(mode: mode),
                    mode: mode,
                    onSaved: onSaved,
                )
            },
            translationViewBuilder: TranslationViewBuilder {
                TranslationView(viewModel: TranslationViewModel.preview())
            },
        ),
        searchView: SearchView(viewModel: SearchViewModel.preview()),
        savedView: SavedView(viewModel: SavedQuotesViewModel.preview()),
        settingsView: SettingsView(
            viewModel: SettingsViewModel.preview(),
            translationViewBuilder: TranslationViewBuilder {
                TranslationView(viewModel: TranslationViewModel.preview())
            },
            archiveViewBuilder: ArchiveViewBuilder {
                ArchiveView(viewModel: ArchiveViewModel.preview())
            },
        ),
    )
    .modelContainer(for: [Quote.self, UserPreferences.self], inMemory: true)
    .environmentObject(FeatureDiscoveryController.preview())
}
