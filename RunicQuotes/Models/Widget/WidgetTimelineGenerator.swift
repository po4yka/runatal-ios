//
//  WidgetTimelineGenerator.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation

struct WidgetDisplayConfiguration: Equatable {
    var collection: QuoteCollection?
    let script: RunicScript?
    let widgetMode: WidgetMode?
    let widgetStyle: WidgetStyle?
    let showsDecorativeGlyphs: Bool?

    func resolved(using preferences: UserPreferencesSnapshot) -> EffectiveWidgetConfiguration {
        EffectiveWidgetConfiguration(
            collection: self.collection ?? preferences.selectedCollection,
            includesPersonal: preferences.widgetIncludesPersonal,
            script: self.script ?? preferences.selectedScript,
            widgetMode: self.widgetMode ?? preferences.widgetMode,
            widgetStyle: self.widgetStyle ?? preferences.widgetStyle,
            showsDecorativeGlyphs: self.showsDecorativeGlyphs ?? preferences.widgetDecorativeGlyphsEnabled,
        )
    }
}

struct EffectiveWidgetConfiguration: Equatable {
    let collection: QuoteCollection
    let includesPersonal: Bool
    let script: RunicScript
    let widgetMode: WidgetMode
    let widgetStyle: WidgetStyle
    let showsDecorativeGlyphs: Bool
}

enum WidgetEntryStatus: String, Equatable, Sendable {
    case quote
    case preview
    case emptyLibrary
    case unavailable

    var isPresentingQuote: Bool {
        self == .quote || self == .preview
    }

    var title: String {
        switch self {
        case .quote, .preview: "Runatal"
        case .emptyLibrary: "No passages in this collection"
        case .unavailable: "Library temporarily unavailable"
        }
    }
}

struct WidgetTimelineEntryData: Equatable {
    var status: WidgetEntryStatus = .quote
    var collection: QuoteCollection = .all
    let date: Date
    let quote: QuoteData?
    let script: RunicScript
    let font: RunicFont
    let theme: AppTheme
    let widgetMode: WidgetMode
    let widgetStyle: WidgetStyle
    let showsDecorativeGlyphs: Bool

    func forDisplay(redactingPersonal: Bool) -> Self? {
        redactingPersonal && self.quote?.isPersonal == true ? nil : self
    }

    var destination: DeepLink {
        guard self.status == .quote, let quote = self.quote else { return .openApp }
        return .openQuote(id: quote.id, script: self.script, mode: self.widgetMode, collection: self.collection)
    }
}

enum WidgetTimelineReloadPolicy: Equatable {
    case atEnd
    case after(Date)
}

struct WidgetTimelineData: Equatable {
    let entries: [WidgetTimelineEntryData]
    let reloadPolicy: WidgetTimelineReloadPolicy
}

protocol WidgetTimelineServicing: Sendable {
    func loadPreferences() throws -> UserPreferencesSnapshot
    func snapshot(for configuration: EffectiveWidgetConfiguration, dates: [Date]) async throws -> [QuoteData]
}

struct WidgetTimelineGenerator {
    var calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = Date.init,
    ) {
        self.calendar = calendar
        self.now = now
    }

    func generateTimeline(
        for configuration: WidgetDisplayConfiguration,
        service: any WidgetTimelineServicing,
        includeNextEntry: Bool = true,
    ) async throws -> WidgetTimelineData {
        let currentDate = self.now()
        let preferences = try service.loadPreferences()
        let configuration = configuration.resolved(using: preferences)
        var dates = [currentDate]
        if includeNextEntry {
            dates.append(self.nextUpdateDate(after: currentDate, mode: configuration.widgetMode))
        }
        let quotes = try await service.snapshot(for: configuration, dates: dates)
        guard quotes.count == dates.count else { throw QuoteRepositoryError.quoteNotFound }
        // Consent can change while the provider reads the library and translations.
        if quotes.contains(where: \.isPersonal) {
            guard configuration.includesPersonal, try service.loadPreferences().widgetIncludesPersonal else {
                throw QuoteRepositoryError.noQuotesAvailable
            }
        }
        let entries = zip(dates, quotes).map { date, quote in
            self.makeEntry(date: date, quote: quote, preferences: preferences, configuration: configuration)
        }
        return WidgetTimelineData(entries: entries, reloadPolicy: .atEnd)
    }

    func fallbackTimeline(at date: Date? = nil, status: WidgetEntryStatus = .unavailable) -> WidgetTimelineData {
        let currentDate = date ?? self.now()
        return WidgetTimelineData(
            entries: [
                WidgetTimelineEntryData(
                    status: status,
                    date: currentDate,
                    quote: nil,
                    script: .elder,
                    font: .noto,
                    theme: .obsidian,
                    widgetMode: .daily,
                    widgetStyle: .runeFirst,
                    showsDecorativeGlyphs: true,
                ),
            ],
            reloadPolicy: .after(currentDate.addingTimeInterval(AppConstants.secondsPerHour)),
        )
    }

    func nextUpdateDate(after date: Date, mode: WidgetMode) -> Date {
        switch mode {
        case .daily:
            self.calendar.date(byAdding: .day, value: 1, to: self.calendar.startOfDay(for: date))
                ?? date.addingTimeInterval(AppConstants.secondsPerDay)
        case .random:
            date.addingTimeInterval(AppConstants.secondsPerHour)
        }
    }

    private func makeEntry(
        date: Date,
        quote: QuoteData,
        preferences: UserPreferencesSnapshot,
        configuration: EffectiveWidgetConfiguration,
    ) -> WidgetTimelineEntryData {
        WidgetTimelineEntryData(
            collection: configuration.collection,
            date: date,
            quote: quote,
            script: configuration.script,
            font: preferences.selectedFont.isCompatible(with: configuration.script)
                ? preferences.selectedFont : RunicFontConfiguration.recommendedFont(for: configuration.script),
            theme: preferences.selectedTheme,
            widgetMode: configuration.widgetMode,
            widgetStyle: configuration.widgetStyle,
            showsDecorativeGlyphs: configuration.showsDecorativeGlyphs,
        )
    }
}
