//
//  QuoteTimelineProvider.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.25.
//

import os
import SwiftData
import SwiftUI
import WidgetKit

/// WidgetKit creates the context. Only its preview flag affects the reading.
protocol WidgetTimelineContext {
    var isPreview: Bool { get }
}

extension TimelineProviderContext: WidgetTimelineContext {}

/// Timeline provider for the runic quotes widget with AppIntent configuration
struct QuoteTimelineProvider: AppIntentTimelineProvider {
    typealias Entry = RunicQuoteEntry
    typealias Intent = RunicQuoteConfigurationIntent

    private static let registeredFactories: Void = registerProviderFactories()
    private static let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "Widget")
    private static let sharedService = Self.makeServiceStore()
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
    func placeholder(in context: some WidgetTimelineContext) -> RunicQuoteEntry {
        RunicQuoteEntry.placeholder()
    }

    /// Provide a snapshot entry for widget preview
    func snapshot(for configuration: RunicQuoteConfigurationIntent, in context: some WidgetTimelineContext) async -> RunicQuoteEntry {
        if context.isPreview {
            return RunicQuoteEntry.placeholder()
        }
        let timeline = await self.loadTimeline(for: configuration, includeNextEntry: false)
        return self.snapshotEntry(from: timeline)
    }

    func snapshotEntry(from timeline: Timeline<RunicQuoteEntry>) -> RunicQuoteEntry {
        timeline.entries.first ?? RunicQuoteEntry(snapshot: self.generator.fallbackTimeline().entries[0])
    }

    /// Provide timeline entries for the widget
    func timeline(for configuration: RunicQuoteConfigurationIntent, in context: some WidgetTimelineContext) async -> Timeline<RunicQuoteEntry> {
        await self.loadTimeline(for: configuration, includeNextEntry: true)
    }

    func loadTimeline(for configuration: RunicQuoteConfigurationIntent, includeNextEntry: Bool) async -> Timeline<RunicQuoteEntry> {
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

    static func makeServiceStore(configuration: ModelConfiguration? = nil) -> WidgetTimelineServiceStore<WidgetLibraryService> {
        WidgetTimelineServiceStore {
            do {
                _ = self.registeredFactories
                let container = try ModelContainerHelper.createSharedContainer(configuration: configuration)
                return WidgetRootComponent(modelContainer: container).timelineService
            } catch {
                self.logger.error("Failed to bootstrap widget root component: \(error.localizedDescription, privacy: .private)")
                throw WidgetError.containerNotFound
            }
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
