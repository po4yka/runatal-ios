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
                    LibraryOpenErrorView(retry: self.library.open)
                }
            }
            .onOpenURL { self.library.enqueue($0) }
        }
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
    @Environment(\.colorScheme) private var scheme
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
                MainTabView(root: self.rootComponent)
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
        .onChange(of: self.bootstrapViewModel.pendingURLs) { _, _ in self.openQueuedURLsIfReady() }
        .modelContainer(self.rootComponent.modelContainer)
        .environment(\.userPreferencesRepository, self.rootComponent.preferencesRepository)
        .environment(\.runicTheme, self.selectedTheme)
        .environmentObject(self.featureDiscoveryController)
        .environmentObject(self.rootComponent.dailyReminderViewModel)
        .environmentObject(self.rootComponent.navigationCoordinator)
        .tint(AppThemePalette.themed(self.selectedTheme, for: self.scheme).accent)
        .background(AppThemePalette.themed(self.selectedTheme, for: self.scheme).background.ignoresSafeArea())
        .task { await self.bootstrapViewModel.prepare() }
    }

    @MainActor
    private func finishBootstrapPresentation() async {
        guard !self.didFinishBootstrapPresentation else { return }
        self.didFinishBootstrapPresentation = true
        // First launch now starts in Read. A UI test must not mark a later launch as returning.
        if ProcessInfo.processInfo.environment["UI_TESTING"] != "1" {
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
