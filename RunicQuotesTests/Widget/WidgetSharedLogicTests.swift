//
//  WidgetSharedLogicTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.serialized, .tags(.widget))
struct DeepLinkTests {
    @Test
    func openQuoteRoundTripsThroughURL() throws {
        let id = UUID()
        let deepLink = DeepLink.openQuote(id: id, script: .younger, mode: .random, collection: .stoic)
        let parsed = try #require(DeepLink.from(url: deepLink.url))

        #expect(parsed == .openQuote(id: id, script: .younger, mode: .random, collection: .stoic))
    }

    @Test
    func everyWidgetChoiceProducesAnUnambiguousQuoteURL() throws {
        let id = UUID()
        var urls = Set<URL>()
        for script in RunicScript.allCases {
            let daily = DeepLink.openDailyQuote(script: script)
            #expect(DeepLink.from(url: daily.url) == daily)
            for mode in WidgetMode.allCases {
                for collection in QuoteCollection.allCases {
                    let link = DeepLink.openQuote(id: id, script: script, mode: mode, collection: collection)
                    let components = try #require(URLComponents(url: link.url, resolvingAgainstBaseURL: false))
                    #expect(components.scheme == AppConstants.urlScheme)
                    #expect(components.host == "quote")
                    #expect(components.queryItems?.count == 4)
                    #expect(urls.insert(link.url).inserted)
                    #expect(DeepLink.from(url: link.url) == link)
                }
            }
        }
    }

    @Test
    func publishedRoutesAndLegacyQuoteWithoutModeRemainValid() throws {
        for link in [DeepLink.openApp, .openDailyQuote(script: nil), .openDailyQuote(script: .elder), .openSettings, .nextQuote] {
            #expect(DeepLink.from(url: link.url) == link)
        }
        let link = DeepLink.openQuote(id: UUID(), script: .cirth, mode: .daily, collection: .motivation)
        let legacy = link.url.absoluteString.replacingOccurrences(of: "&mode=Daily", with: "")
        #expect(try DeepLink.from(url: #require(URL(string: legacy))) == link)
    }

    @Test
    func unexpectedRoutesAndAmbiguousParametersAreRejected() throws {
        let quote = DeepLink.openQuote(id: UUID(), script: .elder, mode: .random, collection: .all).url.absoluteString
        for raw in [
            "runicquotes://unknown", "runicquotes:next", "runicquotes://settings/extra",
            "runicquotes://name:pass@settings", "runicquotes://next:123", "runicquotes://daily#fragment",
            "runicquotes://next?other=true", "runicquotes://daily?script", "runicquotes://daily?script=",
            "runicquotes://daily?script=bad", "runicquotes://daily?invalid=value", "runicquotes://daily?",
            quote + "&id=bad", quote + "&%73cript=Cirth", quote + "&other=value",
            quote.replacingOccurrences(of: "mode=Random", with: "mode=invalid"),
            quote + String(repeating: "a", count: 512),
        ] {
            let url = try #require(URL(string: raw))
            #expect(DeepLink.from(url: url) == nil)
        }
    }

    @Test
    func invalidSchemeReturnsNil() throws {
        #expect(try DeepLink.from(url: #require(URL(string: "https://example.com"))) == nil)
    }

    @Test
    func settingsAndNextURLsUseConfiguredScheme() {
        #expect(DeepLink.openSettings.url.absoluteString == "runicquotes://settings")
        #expect(DeepLink.nextQuote.url.absoluteString == "runicquotes://next")
    }
}

@Suite(.serialized, .tags(.widget))
struct WidgetTimelineGeneratorTests {
    @Test
    func onlyLiveWidgetEntriesLinkToAPassage() {
        let quote = QuoteData.sample
        var entry = WidgetTimelineEntryData(
            collection: .stoic, date: .now, quote: quote, script: .younger, font: .noto,
            theme: .obsidian, widgetMode: .random, widgetStyle: .runeFirst, showsDecorativeGlyphs: true,
        )
        #expect(DeepLink.from(url: entry.destination.url) == .openQuote(id: quote.id, script: .younger, mode: .random, collection: .stoic))
        for status in [WidgetEntryStatus.preview, .emptyLibrary, .unavailable] {
            entry.status = status
            #expect(entry.destination == .openApp)
        }
    }

    @Test
    func appDefaultsAndExplicitOverridesResolveIndependently() {
        var preferences = UserPreferencesSnapshot()
        preferences.selectedScript = .cirth
        preferences.selectedCollection = .stoic
        preferences.widgetMode = .random
        preferences.widgetStyle = .translationFirst
        preferences.widgetDecorativeGlyphsEnabled = false
        let defaults = WidgetDisplayConfiguration(collection: nil, script: nil, widgetMode: nil, widgetStyle: nil, showsDecorativeGlyphs: nil).resolved(using: preferences)
        #expect(defaults.script == .cirth)
        #expect(defaults.collection == .stoic)
        #expect(defaults.widgetMode == .random)
        #expect(defaults.widgetStyle == .translationFirst)
        #expect(!defaults.showsDecorativeGlyphs)
        let explicit = WidgetDisplayConfiguration(collection: .tolkien, script: .elder, widgetMode: .daily, widgetStyle: .runeFirst, showsDecorativeGlyphs: true).resolved(using: preferences)
        #expect(explicit.script == .elder)
        #expect(explicit.collection == .tolkien)
        #expect(explicit.widgetMode == .daily)
        #expect(explicit.widgetStyle == .runeFirst)
        #expect(explicit.showsDecorativeGlyphs)
    }

    @Test
    func dailyModeBuildsCurrentAndNextMidnightEntries() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let service = TestWidgetTimelineService()
        service.preferences.selectedCollection = .stoic
        service.preferences.selectedFont = .babelstone
        service.preferences.selectedTheme = .nordicDawn
        service.dailyQuotes = [
            QuoteData(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 11)), textLatin: "Today", author: "Runatal", runicElder: "ᛏ", runicYounger: nil, runicCirth: nil, isPersonal: false),
            QuoteData(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 12)), textLatin: "Tomorrow", author: "Runatal", runicElder: "ᛞ", runicYounger: nil, runicCirth: nil, isPersonal: false),
        ]

        let generator = WidgetTimelineGenerator(calendar: calendar, now: { now })
        let timeline = try await generator.generateTimeline(
            for: WidgetDisplayConfiguration(
                script: .elder,
                widgetMode: .daily,
                widgetStyle: .runeFirst,
                showsDecorativeGlyphs: true,
            ),
            service: service,
        )

        #expect(timeline.entries.count == 2)
        #expect(timeline.entries[0].quote?.textLatin == "Today")
        #expect(timeline.entries[1].quote?.textLatin == "Tomorrow")
        #expect(timeline.entries[0].font == .babelstone)
        #expect(timeline.entries[0].theme == .nordicDawn)
        #expect(timeline.entries[1].date == calendar.startOfDay(for: now.addingTimeInterval(AppConstants.secondsPerDay)))
        #expect(timeline.reloadPolicy == .atEnd)
        #expect(service.snapshotRequests == [.stoic])
        #expect(service.requestedDates == [timeline.entries.map(\.date)])
        #expect(service.requestedModes == [.daily])
        #expect(service.preferenceReads == 1)
    }

    @Test
    func randomModeUsesHourlyRefreshAndRandomQuotes() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let service = TestWidgetTimelineService()
        service.randomQuotes = [
            QuoteData(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 13)), textLatin: "First", author: "Runatal", runicElder: nil, runicYounger: "ᚠ", runicCirth: nil, isPersonal: false),
            QuoteData(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 14)), textLatin: "Second", author: "Runatal", runicElder: nil, runicYounger: "ᛋ", runicCirth: nil, isPersonal: false),
        ]

        let generator = WidgetTimelineGenerator(now: { now })
        let timeline = try await generator.generateTimeline(
            for: WidgetDisplayConfiguration(
                script: .younger,
                widgetMode: .random,
                widgetStyle: .translationFirst,
                showsDecorativeGlyphs: false,
            ),
            service: service,
        )

        #expect(timeline.entries[0].quote?.textLatin == "First")
        #expect(timeline.entries[1].quote?.textLatin == "Second")
        #expect(timeline.entries[1].date == now.addingTimeInterval(AppConstants.secondsPerHour))
        #expect(timeline.entries[0].showsDecorativeGlyphs == false)
        #expect(service.snapshotRequests == [.all])
        #expect(service.requestedDates == [timeline.entries.map(\.date)])
        #expect(service.requestedModes == [.random])
        #expect(service.preferenceReads == 1)
    }

    @Test
    func snapshotOnlyRequestsTheCurrentPassageAndUsesTheSamePrivacySetting() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let service = TestWidgetTimelineService()
        let generator = WidgetTimelineGenerator(now: { now })
        let configuration = WidgetDisplayConfiguration(script: nil, widgetMode: nil, widgetStyle: nil, showsDecorativeGlyphs: nil)
        for includesPersonal in [false, true] {
            service.preferences.widgetIncludesPersonal = includesPersonal
            let result = try await generator.generateTimeline(for: configuration, service: service, includeNextEntry: false)
            #expect(result.entries.map(\.date) == [now])
            #expect(service.requestedDates.last == [now])
            #expect(service.personalSelections.last == includesPersonal)
        }
        #expect(service.preferenceReads == 2)
    }

    @Test
    func personalEntriesRequireConsentBeforeAndAfterTheSnapshot() async {
        let configuration = WidgetDisplayConfiguration(script: nil, widgetMode: nil, widgetStyle: nil, showsDecorativeGlyphs: nil)
        let privateQuote = QuoteData(id: UUID(), textLatin: "My passage", author: "Reader", runicElder: nil, runicYounger: nil, runicCirth: nil)
        for includesPersonal in [false, true] {
            for includeNextEntry in [false, true] {
                let service = TestWidgetTimelineService()
                service.preferences.widgetIncludesPersonal = includesPersonal
                service.revokeOnSnapshot = includesPersonal
                service.dailyQuotes = includeNextEntry ? [.sample, privateQuote] : [privateQuote]
                await #expect(throws: QuoteRepositoryError.noQuotesAvailable) {
                    try await WidgetTimelineGenerator().generateTimeline(for: configuration, service: service, includeNextEntry: includeNextEntry)
                }
            }
        }
    }

    @Test
    func serviceStoreRetriesAfterFailureThenSharesOneSuccessfulBootstrap() async throws {
        let service = TestWidgetTimelineService()
        let store = WidgetTimelineServiceStore { try service.bootstrapAfterFirstFailure() }
        await #expect(throws: QuoteRepositoryError.self) { try await store.service() }
        _ = try await store.service()
        _ = try await store.service()
        #expect(service.bootstrapAttempts == 2)
    }

    @Test
    func incompatibleGlobalFontUsesTheWidgetScriptsCompatibleFont() async throws {
        let service = TestWidgetTimelineService()
        service.preferences.selectedFont = .cirth
        let timeline = try await WidgetTimelineGenerator().generateTimeline(
            for: WidgetDisplayConfiguration(collection: .all, script: .elder, widgetMode: .daily, widgetStyle: .runeFirst, showsDecorativeGlyphs: nil),
            service: service,
        )
        #expect(timeline.entries.allSatisfy { $0.font == .noto && $0.font.isCompatible(with: $0.script) })
    }

    @Test
    func dailyRefreshUsesNextLocalMidnightAcrossShortAndLongDSTDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let generator = WidgetTimelineGenerator(calendar: calendar)
        for (month, day, hours) in [(3, 8, 23), (11, 1, 25)] {
            let midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
            let next = generator.nextUpdateDate(after: midnight, mode: .daily)
            #expect(next > midnight)
            #expect(next.timeIntervalSince(midnight) == Double(hours) * 3600)
            #expect(calendar.component(.hour, from: next) == 0)
            #expect(calendar.component(.day, from: next) == day + 1)
        }
    }

    @Test
    func fallbackTimelineShowsUnavailableStateAndHourlyRetry() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let generator = WidgetTimelineGenerator(now: { now })
        let timeline = generator.fallbackTimeline()

        #expect(timeline.entries.count == 1)
        #expect(timeline.entries[0].quote == nil && timeline.entries[0].status == .unavailable)
        #expect(timeline.entries[0].widgetMode == .daily)

        if case .after(let retryDate) = timeline.reloadPolicy {
            #expect(retryDate == now.addingTimeInterval(AppConstants.secondsPerHour))
        } else {
            #expect(Bool(false))
        }
    }
}

private final class TestWidgetTimelineService: WidgetTimelineServicing, @unchecked Sendable {
    var preferences = UserPreferencesSnapshot()
    var dailyQuotes: [QuoteData] = [.sample, .sample]
    var randomQuotes: [QuoteData] = [.sample, .sample]
    var revokeOnSnapshot = false

    private(set) var snapshotRequests: [QuoteCollection] = []
    private(set) var requestedDates: [[Date]] = []
    private(set) var requestedModes: [WidgetMode] = []
    private(set) var personalSelections: [Bool] = []
    private(set) var preferenceReads = 0
    private(set) var bootstrapAttempts = 0

    func bootstrapAfterFirstFailure() throws -> TestWidgetTimelineService {
        self.bootstrapAttempts += 1
        guard self.bootstrapAttempts > 1 else { throw QuoteRepositoryError.quoteNotFound }
        return self
    }

    func loadPreferences() throws -> UserPreferencesSnapshot {
        self.preferenceReads += 1
        return self.preferences
    }

    func snapshot(for configuration: EffectiveWidgetConfiguration, dates: [Date]) async throws -> [QuoteData] {
        if self.revokeOnSnapshot { self.preferences.widgetIncludesPersonal = false }
        self.snapshotRequests.append(configuration.collection)
        self.requestedDates.append(dates)
        self.requestedModes.append(configuration.widgetMode)
        self.personalSelections.append(configuration.includesPersonal)
        return dates.map { _ in
            switch configuration.widgetMode {
            case .daily: self.dailyQuotes.removeFirst()
            case .random: self.randomQuotes.removeFirst()
            }
        }
    }
}
