//
//  AppRootComponent.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import NeedleFoundation
import SwiftData

/// Construct the container and actor-owned contexts together off the UI executor.
/// Only the container and the actors cross back to the window.
struct LibraryStore: Sendable {
    let modelContainer: ModelContainer
    let quoteProvider: QuoteProvider
    let translationProvider: TranslationProvider
    let databaseCoordinator: DatabaseCoordinator
    let translationService = HistoricalTranslationService()

    @concurrent
    static func open() async throws -> Self {
        try Self(modelContainer: ModelContainerHelper.createMainContainer())
    }

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.quoteProvider = QuoteProvider(modelContainer: modelContainer)
        self.translationProvider = TranslationProvider(modelContainer: modelContainer)
        self.databaseCoordinator = DatabaseCoordinator(modelContainer: modelContainer, translationService: self.translationService)
    }
}

@MainActor
final class AppRootComponent: BootstrapComponent {
    private let store: LibraryStore
    var modelContainer: ModelContainer { self.store.modelContainer }
    var quoteProvider: QuoteProvider { self.store.quoteProvider }
    var translationProvider: TranslationProvider { self.store.translationProvider }

    init(store: LibraryStore) {
        self.store = store
        super.init()
    }

    var bootstrapViewModel: AppBootstrapViewModel {
        shared { AppBootstrapViewModel(database: self.store.databaseCoordinator) }
    }

    var readingAppearanceController: ReadingAppearanceController {
        shared { ReadingAppearanceController(repository: self.preferencesRepository, quotes: self.quoteProvider, translations: self.translationProvider) }
    }

    var dailyReminderViewModel: DailyReminderViewModel {
        shared {
            DailyReminderViewModel(
                client: SystemDailyReminderClient(),
                preferencesRepository: self.preferencesRepository,
                canManageReminders: !self.modelContainer.configurations.contains(where: \.isStoredInMemoryOnly),
            )
        }
    }

    var widgetRefreshCoordinator: WidgetRefreshCoordinator {
        shared { WidgetRefreshCoordinator(reloader: SystemWidgetReloader()) }
    }

    var preferencesRepository: SwiftDataUserPreferencesRepository {
        let modelContext = self.modelContainer.mainContext
        return shared {
            SwiftDataUserPreferencesRepository(modelContext: modelContext)
        }
    }

    var quoteRepository: SwiftDataQuoteRepository {
        let modelContext = self.modelContainer.mainContext
        return shared {
            SwiftDataQuoteRepository(
                modelContext: modelContext,
            )
        }
    }

    /// Each window owns its builders. Caching these closures here would retain the root.
    var createEditQuoteViewBuilder: CreateEditQuoteViewBuilder {
        CreateEditQuoteViewBuilder { mode, onSaved in
            CreateEditQuoteFeatureComponent(
                parent: self,
                quoteRepository: self.quoteRepository,
                mode: mode,
                onSaved: onSaved,
            ).view()
        }
    }

    var translationViewBuilder: TranslationViewBuilder {
        TranslationViewBuilder {
            TranslationFeatureComponent(
                parent: self,
                quoteRepository: self.quoteRepository,
                preferencesRepository: self.preferencesRepository,
                translationService: self.store.translationService,
            ).view()
        }
    }

    var archiveViewBuilder: ArchiveViewBuilder {
        ArchiveViewBuilder {
            ArchiveFeatureComponent(parent: self, quoteProvider: self.quoteProvider).view()
        }
    }

    var quoteFeatureComponent: QuoteFeatureComponent {
        QuoteFeatureComponent(
            parent: self,
            quoteProvider: self.quoteProvider,
            translationProvider: self.translationProvider,
            preferencesRepository: self.preferencesRepository,
            createEditQuoteViewBuilder: self.createEditQuoteViewBuilder,
        )
    }

    var savedQuotesViewModel: SavedQuotesViewModel {
        shared { SavedQuotesViewModel(preferencesRepository: self.preferencesRepository) }
    }

    var searchFeatureComponent: SearchFeatureComponent {
        SearchFeatureComponent(parent: self, quoteProvider: self.quoteProvider)
    }

    var settingsFeatureComponent: SettingsFeatureComponent {
        SettingsFeatureComponent(
            parent: self,
            preferencesRepository: self.preferencesRepository,
        )
    }
}
