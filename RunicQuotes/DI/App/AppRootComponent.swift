//
//  AppRootComponent.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import NeedleFoundation
import SwiftData

@MainActor
final class AppRootComponent: BootstrapComponent {
    let modelContainer: ModelContainer

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        super.init()
    }

    var bootstrapViewModel: AppBootstrapViewModel {
        shared { AppBootstrapViewModel(database: self.databaseCoordinator) }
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

    var translationService: HistoricalTranslationService {
        shared {
            HistoricalTranslationService()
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

    var quoteProvider: QuoteProvider {
        shared {
            QuoteProvider(modelContainer: self.modelContainer)
        }
    }

    var translationProvider: TranslationProvider {
        shared {
            TranslationProvider(modelContainer: self.modelContainer)
        }
    }

    var databaseCoordinator: DatabaseCoordinator {
        shared {
            DatabaseCoordinator(
                modelContainer: self.modelContainer,
                translationService: self.translationService,
            )
        }
    }

    var createEditQuoteViewBuilder: CreateEditQuoteViewBuilder {
        shared {
            CreateEditQuoteViewBuilder { mode, onSaved in
                CreateEditQuoteFeatureComponent(
                    parent: self,
                    quoteRepository: self.quoteRepository,
                    mode: mode,
                    onSaved: onSaved,
                ).view()
            }
        }
    }

    var translationViewBuilder: TranslationViewBuilder {
        shared {
            TranslationViewBuilder {
                TranslationFeatureComponent(
                    parent: self,
                    quoteRepository: self.quoteRepository,
                    preferencesRepository: self.preferencesRepository,
                    translationService: self.translationService,
                ).view()
            }
        }
    }

    var archiveViewBuilder: ArchiveViewBuilder {
        shared {
            ArchiveViewBuilder {
                ArchiveFeatureComponent(parent: self, quoteProvider: self.quoteProvider).view()
            }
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
