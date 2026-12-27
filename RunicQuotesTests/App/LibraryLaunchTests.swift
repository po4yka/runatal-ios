//
//  LibraryLaunchTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    import Foundation
    @testable import RunicQuotes
    import SwiftUI
    import Testing
    import UserNotifications

    @MainActor
    @Suite(.serialized, .tags(.utility))
    struct LibraryLaunchTests {
        @Test
        func queuedRoutesSurviveAnOpenFailureAndJoinLiveResponsesInOrder() async throws {
            let store = try LibraryStore(modelContainer: TestSupport.makeModelContainer())
            var opens = 0
            var installed: DailyReminderNotificationDelegate?
            let library = AppLibrary {
                opens += 1
                if opens == 1 { throw ModelContainerError.containerNotAvailable }
                return store
            } installDelegate: { installed = $0 }
            let delegate = try #require(installed)
            let first = DeepLink.openSettings.url
            let last = DeepLink.nextQuote.url
            library.enqueue(first)
            library.open()
            try #require(await TestSupport.eventually { !library.isOpening })
            #expect(library.root == nil)
            #expect(opens == 1)
            library.open()
            try #require(await TestSupport.eventually { library.root != nil })
            let root = try #require(library.root)
            #expect(root.modelContainer === store.modelContainer)
            let bootstrap = root.bootstrapViewModel
            #expect(bootstrap.pendingURLs == [first])
            var completions = 0
            delegate.receive(
                action: UNNotificationDefaultActionIdentifier,
                request: SystemDailyReminderClient.request(at: .morning),
            ) { completions += 1 }
            #expect(completions == 1)
            try #require(await TestSupport.eventually { bootstrap.pendingURLs.count == 2 })
            library.enqueue(last)
            library.open()
            #expect(opens == 2)
            #expect(bootstrap.pendingURLs == [first, DeepLink.openDailyQuote(script: nil).url, last])
            #expect(bootstrap.consumePendingURLs().isEmpty)
        }

        @Test
        func failedPreparationKeepsRoutesUntilAnActiveWindowCanPresentTheLibrary() async throws {
            let store = try LibraryStore(modelContainer: TestSupport.makeModelContainer())
            let root = AppRootComponent(store: store)
            try root.preferencesRepository.apply([.theme(.parchment)])
            let bootstrap = AppBootstrapViewModel(database: RecoverableLaunchDatabase(database: store.databaseCoordinator))
            let route = DeepLink.openApp.url
            bootstrap.enqueue(route)
            let navigation = QuoteNavigationCoordinator(selectedTab: .runes)
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(AppTheme.obsidian.rawValue, forKey: AppConstants.selectedThemeStorageKey)
            let host = await CoverageHost(
                LibraryView(
                    rootComponent: root,
                    featureDiscoveryController: FeatureDiscoveryController(),
                    bootstrapViewModel: bootstrap,
                )
                .environmentObject(navigation)
                .environment(\.scenePhase, .active)
                .defaultAppStorage(defaults),
            )
            defer { host.close() }
            try #require(await TestSupport.eventually {
                if case .failed = bootstrap.phase { return true }
                return false
            })
            #expect(host.image() != nil)
            #expect(bootstrap.pendingURLs == [route])
            #expect(navigation.selectedTab == .runes)
            #expect(defaults.string(forKey: AppConstants.selectedThemeStorageKey) == AppTheme.obsidian.rawValue)

            await bootstrap.prepare()
            try #require(bootstrap.phase == .ready)
            try #require(await TestSupport.eventually {
                bootstrap.pendingURLs.isEmpty && navigation.selectedTab == .home
                    && defaults.string(forKey: AppConstants.selectedThemeStorageKey) == AppTheme.parchment.rawValue
            })
            navigation.selectedTab = .runes
            bootstrap.enqueue(route)
            #expect(await TestSupport.eventually { bootstrap.pendingURLs.isEmpty && navigation.selectedTab == .home })
        }

        @Test
        func unreadablePreferencesLeaveTheWindowThemeUnchanged() {
            let preferences = TestPreferencesRepository()
            preferences.snapshotResult = .failure(TestError(message: "Private store path"))
            #expect(LibraryView.storedTheme(in: preferences) == nil)
        }

        @Test
        func undoRejectsAStaleArchiveReceiptAndAcceptsTheLatestOne() throws {
            let root = try AppRootComponent(store: LibraryStore(modelContainer: TestSupport.makeModelContainer()))
            let navigation = QuoteNavigationCoordinator()
            let tabs = MainTabView(root: root, navigation: navigation)
            let repository = root.quoteRepository
            let quote = try repository.createQuote(textLatin: "wolf", author: "Reader", source: nil, collection: .stoic)
            let deleted = try repository.softDeleteQuote(id: quote.id)
            navigation.recentlyArchived = deleted
            #expect(tabs.undoArchive(quote) == QuoteRepositoryError.conflictingEdit.userMessage)
            #expect(navigation.recentlyArchived == deleted)
            #expect(try repository.quote(id: quote.id)?.isDeleted == true)
            #expect(tabs.undoArchive(deleted) == nil)
            #expect(navigation.recentlyArchived == nil)
            #expect(try repository.quote(id: quote.id)?.isDeleted == false)
        }
    }

    private actor RecoverableLaunchDatabase: AppDatabasePreparing {
        private let database: DatabaseCoordinator
        private var firstAttempt = true

        init(database: DatabaseCoordinator) {
            self.database = database
        }

        func seedIfNeeded() async throws {
            if self.firstAttempt {
                self.firstAttempt = false
                throw TestError(message: "Store unavailable")
            }
            try await self.database.seedIfNeeded()
        }

        func purgeExpiredQuotes() async throws {
            try await self.database.purgeExpiredQuotes()
        }

        func backfillTranslations() async {
            await self.database.backfillTranslations()
        }
    }
#endif
