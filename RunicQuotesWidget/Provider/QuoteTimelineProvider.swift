//
//  QuoteTimelineProvider.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.25.
//

import os
import SwiftUI
import WidgetKit

/// Timeline provider for the runic quotes widget with AppIntent configuration
struct QuoteTimelineProvider: AppIntentTimelineProvider {
    private static let registeredFactories: Void = registerProviderFactories()
    private static let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "Widget")
    private static let sharedService = WidgetTimelineServiceStore(makeService: Self.bootstrapTimelineService)
    private let serviceStore: WidgetTimelineServiceStore<WidgetLibraryService>
    private let generator: WidgetTimelineGenerator

    init(
        serviceStore: WidgetTimelineServiceStore<WidgetLibraryService> = Self.sharedService,
        generator: WidgetTimelineGenerator = WidgetTimelineGenerator(),
    ) {
        self.serviceStore = serviceStore
        self.generator = generator
    }

    // MARK: - AppIntentTimelineProvider Methods

    /// Provide a placeholder entry for widget gallery
    func placeholder(in context: Context) -> RunicQuoteEntry {
        RunicQuoteEntry.placeholder()
    }

    /// Provide a snapshot entry for widget preview
    func snapshot(for configuration: RunicQuoteConfigurationIntent, in context: Context) async -> RunicQuoteEntry {
        if context.isPreview {
            return RunicQuoteEntry.placeholder()
        }
        return await self.loadTimeline(for: configuration, includeNextEntry: false).entries.first
            ?? RunicQuoteEntry(snapshot: self.generator.fallbackTimeline().entries[0])
    }

    /// Provide timeline entries for the widget
    func timeline(for configuration: RunicQuoteConfigurationIntent, in context: Context) async -> Timeline<RunicQuoteEntry> {
        await self.loadTimeline(for: configuration, includeNextEntry: true)
    }

    private func loadTimeline(for configuration: RunicQuoteConfigurationIntent, includeNextEntry: Bool) async -> Timeline<RunicQuoteEntry> {
        let displayConfiguration = WidgetDisplayConfiguration(
            collection: configuration.collection.value,
            script: configuration.script.toRunicScript,
            widgetMode: configuration.mode.toWidgetMode,
            widgetStyle: configuration.style.toWidgetStyle,
            showsDecorativeGlyphs: configuration.decorativeGlyphs.value,
        )

        do {
            let service = try await self.serviceStore.service()
            let timelineData = try await generator.generateTimeline(
                for: displayConfiguration,
                service: service,
                includeNextEntry: includeNextEntry,
            )
            return Timeline(
                entries: timelineData.entries.map(RunicQuoteEntry.init(snapshot:)),
                policy: self.timelinePolicy(for: timelineData.reloadPolicy),
            )
        } catch {
            Self.logger.error("Widget timeline error: \(error.localizedDescription, privacy: .private)")
            let status: WidgetEntryStatus = if let quoteError = error as? QuoteRepositoryError, case .noQuotesAvailable = quoteError {
                .emptyLibrary
            } else {
                .unavailable
            }
            let timelineData = self.generator.fallbackTimeline(status: status)
            return Timeline(
                entries: timelineData.entries.map(RunicQuoteEntry.init(snapshot:)),
                policy: self.timelinePolicy(for: timelineData.reloadPolicy),
            )
        }
    }

    // MARK: - Private Methods

    private func timelinePolicy(for policy: WidgetTimelineReloadPolicy) -> TimelineReloadPolicy {
        switch policy {
        case .atEnd:
            .atEnd
        case .after(let date):
            .after(date)
        }
    }

    private static func bootstrapTimelineService() throws -> WidgetLibraryService {
        do {
            _ = self.registeredFactories
            let rootComponent = try WidgetRootComponent(modelContainer: ModelContainerHelper.createSharedContainer())
            return rootComponent.timelineService
        } catch {
            self.logger.error("Failed to bootstrap widget root component: \(error.localizedDescription, privacy: .private)")
            throw WidgetError.containerNotFound
        }
    }
}

/// Widget-specific errors
enum WidgetError: LocalizedError {
    case noQuotesAvailable
    case containerNotFound

    var errorDescription: String? {
        switch self {
        case .noQuotesAvailable:
            "No quotes available in the database"
        case .containerNotFound:
            "Could not access shared container"
        }
    }
}
