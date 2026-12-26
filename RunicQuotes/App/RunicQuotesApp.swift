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
    private let privacyCover = ScenePrivacyCover()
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
            LibraryWindow(library: self.library, featureDiscoveryController: self.featureDiscoveryController)
        }
    }
}

/// A URL belongs to its receiving window, including while the store is opening.
private struct LibraryWindow: View {
    @ObservedObject var library: AppLibrary
    let featureDiscoveryController: FeatureDiscoveryController
    @StateObject private var navigation = QuoteNavigationCoordinator(selectedTab: Self.startTab)

    private static var startTab: AppTab {
        #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if environment["UI_TESTING"] == "1", environment["UI_TEST_OPEN_TRANSLATION"] == "1" { return .studio }
        #endif
        return .home
    }

    var body: some View {
        Group {
            if let root = self.library.root {
                LibraryView(
                    rootComponent: root,
                    featureDiscoveryController: self.featureDiscoveryController,
                    bootstrapViewModel: root.bootstrapViewModel,
                )
            } else if self.library.isOpening {
                ProgressView("Preparing your library").accessibilityIdentifier("library_bootstrap_loading")
            } else {
                LibraryOpenErrorView(retry: self.library.open)
            }
        }
        .environmentObject(self.navigation)
        .onOpenURL { self.navigation.open($0) }
    }
}

private struct LibraryOpenErrorView: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage(AppConstants.selectedThemeStorageKey) private var selectedThemeRaw = AppTheme.obsidian.rawValue
    let retry: () -> Void

    var body: some View {
        let palette = AppThemePalette.themed(.fromStorage(self.selectedThemeRaw), for: self.scheme)
        ContentUnavailableView {
            Label("Your library could not be opened", systemImage: "externaldrive.badge.exclamationmark")
                .font(.system(.title2, design: .serif).weight(.medium))
                .foregroundStyle(palette.textPrimary)
                .accessibilityIdentifier("database_error_banner")
        } description: {
            Text("Check that your device is unlocked and has enough free space.")
                .foregroundStyle(palette.textSecondary)
        } actions: {
            Button("Try again", action: self.retry)
                .accessibilityIdentifier("database_retry_button")
        }
        .tint(palette.accent)
        .background(palette.background.ignoresSafeArea())
    }
}

/// Keep launch routes while the persistent store is unavailable. Only a real store can mount the library.
@MainActor
private final class AppLibrary: ObservableObject {
    @Published private(set) var root: AppRootComponent?
    @Published private(set) var isOpening = false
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
        guard self.root == nil, !self.isOpening else { return }
        self.isOpening = true
        Task { await self.openStore() }
    }

    private func openStore() async {
        defer { self.isOpening = false }
        do {
            #if DEBUG
                if self.failFirstOpen {
                    self.failFirstOpen = false
                    throw ModelContainerError.containerNotAvailable
                }
            #endif
            let store = try await LibraryStore.open()
            let root = AppRootComponent(store: store)
            _ = root.widgetRefreshCoordinator
            for url in self.pendingURLs { root.bootstrapViewModel.enqueue(url) }
            self.pendingURLs.removeAll()
            self.root = root
        } catch {
            Logger(subsystem: AppConstants.loggingSubsystem, category: "App").error("Failed to open the library: \(error.localizedDescription, privacy: .private)")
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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var navigation: QuoteNavigationCoordinator
    @State private var isMainTabMounted = false
    @State private var didFinishBootstrapPresentation = false

    private var selectedTheme: AppTheme {
        AppTheme.fromStorage(self.selectedThemeRaw)
    }

    var body: some View {
        ZStack {
            switch self.bootstrapViewModel.phase {
            case .loading:
                ProgressView("Preparing your library").accessibilityIdentifier("library_bootstrap_loading")
            case .ready:
                MainTabView(root: self.rootComponent, navigation: self.navigation)
                    .onAppear { self.isMainTabMounted = true; self.openQueuedURLsIfReady() }
                    .onDisappear { self.isMainTabMounted = false }
                    .task { await self.finishBootstrapPresentation() }
            case .failed(let message):
                VStack(spacing: DesignTokens.Spacing.md) {
                    Text("Your library could not be prepared")
                    Text(message)
                    Button("Try again") { Task { await self.bootstrapViewModel.prepare() } }
                }.accessibilityIdentifier("library_bootstrap_error")
            }
        }
        .onChange(of: self.scenePhase) { _, _ in self.openQueuedURLsIfReady() }
        .onChange(of: self.bootstrapViewModel.pendingURLs) { _, _ in self.openQueuedURLsIfReady() }
        .modelContainer(self.rootComponent.modelContainer)
        .environment(\.userPreferencesRepository, self.rootComponent.preferencesRepository)
        .environment(\.runicTheme, self.selectedTheme)
        .environmentObject(self.featureDiscoveryController)
        .environmentObject(self.rootComponent.dailyReminderViewModel)
        .tint(AppThemePalette.themed(self.selectedTheme, for: self.scheme).accent)
        .background(AppThemePalette.themed(self.selectedTheme, for: self.scheme).background.ignoresSafeArea())
        .task { await self.bootstrapViewModel.prepare() }
    }

    @MainActor
    private func finishBootstrapPresentation() async {
        guard !self.didFinishBootstrapPresentation else { return }
        self.didFinishBootstrapPresentation = true
        // First launch now starts in Read. A UI test must not mark a later launch as returning.
        if !self.hasCompletedOnboarding, !self.featureDiscoveryController.isUITesting {
            self.hasCompletedOnboarding = true
        }
        self.featureDiscoveryController.updateOnboardingCompleted(true)
        await self.syncThemeFromPreferences()
        await self.rootComponent.dailyReminderViewModel.onAppear()
    }

    @MainActor
    private func syncThemeFromPreferences() async {
        do {
            let storedTheme = try rootComponent.preferencesRepository.snapshot().selectedTheme.rawValue
            if self.selectedThemeRaw != storedTheme {
                self.selectedThemeRaw = storedTheme
            }
        } catch {
            Self.logger.error("Failed to sync selected theme: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Notification responses have no SwiftUI window. Let one active window claim the queue.
    private func openQueuedURLsIfReady() {
        guard self.scenePhase == .active, self.isMainTabMounted else { return }
        for url in self.bootstrapViewModel.consumePendingURLs() {
            self.navigation.open(url)
        }
    }
}
