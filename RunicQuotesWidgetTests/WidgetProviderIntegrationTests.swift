//
//  WidgetProviderIntegrationTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
import SwiftData
import SwiftUI
import Testing
import UIKit
import WidgetKit

@Suite(.serialized, .tags(.widget))
struct WidgetProviderIntegrationTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private struct Context: WidgetTimelineContext {
        let isPreview: Bool
    }

    @Test
    func galleryAndPlaceholderDoNotOpenTheLibrary() async {
        let provider = self.provider {
            Issue.record("A preview must not request the user's library.")
            throw WidgetError.containerNotFound
        }
        let context = Context(isPreview: true)
        let placeholder = provider.placeholder(in: context)
        let preview = await provider.snapshot(for: RunicQuoteConfigurationIntent(), in: context)
        for entry in [placeholder, preview] {
            #expect(entry.snapshot.status == .preview)
            #expect(entry.snapshot.quote == .sample)
            #expect(entry.snapshot.destination == .openApp)
        }
    }

    @Test
    func liveSnapshotMatchesTheFirstReadingFromTheBootstrappedTimeline() async throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let now = self.now
        let provider = QuoteTimelineProvider(
            serviceStore: QuoteTimelineProvider.makeServiceStore(configuration: configuration),
            generator: WidgetTimelineGenerator(now: { now }),
        )
        let intent = RunicQuoteConfigurationIntent()
        intent.collection = .stoic
        intent.mode = .daily
        let context = Context(isPreview: false)
        let current = await provider.snapshot(for: intent, in: context)
        let timeline = await provider.timeline(for: intent, in: context)
        #expect(current.date == now)
        #expect(current.snapshot.status == .quote)
        #expect(current.snapshot.collection == .stoic)
        #expect(current.snapshot.quote?.isPersonal == false)
        #expect(timeline.entries.count == 2)
        #expect(timeline.policy == .atEnd)
        #expect(try #require(timeline.entries.first).snapshot == current.snapshot)
    }

    @Test
    func corruptStoreIsNotReplacedAndWaitsAnHourBeforeAnotherAttempt() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "library.store")
        let contents = Data("not a database".utf8)
        try contents.write(to: url)
        let store = QuoteTimelineProvider.makeServiceStore(configuration: ModelConfiguration(url: url, allowsSave: false, cloudKitDatabase: .none))
        await #expect(throws: WidgetError.containerNotFound) { try await store.service() }
        let now = self.now
        let provider = QuoteTimelineProvider(serviceStore: store, generator: WidgetTimelineGenerator(now: { now }))
        let timeline = await provider.timeline(for: RunicQuoteConfigurationIntent(), in: Context(isPreview: false))
        try self.checkFallback(timeline, status: .unavailable)
        #expect(try Data(contentsOf: url) == contents)
    }

    @Test
    func emptyTimelineCannotExposeGalleryContentInALiveSnapshot() {
        let provider = QuoteTimelineProvider()
        let entry = provider.snapshotEntry(from: Timeline(entries: [], policy: .never))
        #expect(entry.snapshot.status == .unavailable)
        #expect(entry.snapshot.quote == nil)
        #expect(entry.snapshot.destination == .openApp)
    }

    @MainActor
    @Test
    func widgetContentUsesTheConfiguredPaperAndRespondsToAppearance() throws {
        let entry = RunicQuoteEntry.placeholder()
        let view = RunicQuoteWidget.content(for: entry)
        let light = try self.image(view.environment(\.colorScheme, .light))
        let dark = try self.image(view.environment(\.colorScheme, .dark))
        #expect(light != dark)
        for appearance in [ColorScheme.light, .dark] {
            let background = WidgetBackgroundView(entry: entry).environment(\.colorScheme, appearance)
            let expected = AppThemePalette.themed(entry.snapshot.theme, for: appearance).background
            #expect(try self.image(background) == self.image(expected))
        }
    }

    @Test
    func snapshotUsesTheSharedStoreAndTimelineAppliesInstanceOverrides() async throws {
        registerProviderFactories()
        let container = ModelContainerHelper.createPlaceholderContainer()
        let preferences = SwiftDataUserPreferencesRepository(modelContext: ModelContext(container))
        let original = try preferences.apply([
            .script(.younger), .widgetMode(.daily), .collection(.motivation), .widgetStyle(.runeFirst),
            .decorativeGlyphs(true), .theme(.parchment),
        ])
        let component = WidgetRootComponent(modelContainer: container)
        let service = component.timelineService
        let provider = self.provider { service }
        let snapshot = await provider.loadTimeline(for: RunicQuoteConfigurationIntent(), includeNextEntry: false)
        #expect(snapshot.entries.map(\.date) == [self.now])
        let current = try #require(snapshot.entries.first?.snapshot)
        #expect(current.status == .quote)
        #expect(current.collection == .motivation)
        #expect(current.script == .younger)
        #expect(current.widgetMode == .daily)
        #expect(current.widgetStyle == .runeFirst)
        #expect(current.showsDecorativeGlyphs)

        let intent = RunicQuoteConfigurationIntent()
        intent.script = .cirth
        intent.collection = .stoic
        intent.mode = .random
        intent.style = .translationFirst
        intent.decorativeGlyphs = .disabled
        let timeline = await provider.loadTimeline(for: intent, includeNextEntry: true)
        #expect(timeline.policy == .atEnd)
        #expect(timeline.entries.map(\.date) == [self.now, self.now.addingTimeInterval(3600)])
        let repository = SwiftDataQuoteRepository(modelContext: ModelContext(container))
        let ids = try Set(repository.allQuotes().filter(QuoteCollection.stoic.contains).map(\.id))
        for entry in timeline.entries {
            let quote = try #require(entry.snapshot.quote)
            #expect(ids.contains(quote.id))
            #expect(!quote.isPersonal)
            #expect(entry.snapshot.theme == .parchment)
            #expect(entry.snapshot.font == .cirth)
            #expect(entry.snapshot.widgetStyle == .translationFirst)
            #expect(!entry.snapshot.showsDecorativeGlyphs)
            #expect(DeepLink.from(url: entry.snapshot.destination.url) == .openQuote(id: quote.id, script: .cirth, mode: .random, collection: .stoic))
        }
        #expect(try preferences.snapshot() == original)
    }

    @Test
    func hiddenCollectionReturnsAnEmptyEntryAndDoesNotSubstituteAnotherCollection() async throws {
        let container = ModelContainerHelper.createPlaceholderContainer()
        let repository = SwiftDataQuoteRepository(modelContext: ModelContext(container))
        try repository.seedIfNeeded()
        let stoic = try repository.allQuotes().filter(QuoteCollection.stoic.contains)
        try #require(!stoic.isEmpty)
        for quote in stoic {
            _ = try repository.hideQuote(id: quote.id)
        }
        #expect(try !repository.allQuotes().isEmpty)
        let intent = RunicQuoteConfigurationIntent()
        intent.collection = .stoic
        let provider = self.provider { WidgetLibraryService(modelContainer: container) }
        let timeline = await provider.loadTimeline(for: intent, includeNextEntry: true)
        try self.checkFallback(timeline, status: .emptyLibrary)
    }

    @Test
    func containerFailureRetriesInOneHourWithoutPublishingPreviewContent() async throws {
        let provider = self.provider { throw WidgetError.containerNotFound }
        let timeline = await provider.loadTimeline(for: RunicQuoteConfigurationIntent(), includeNextEntry: false)
        try self.checkFallback(timeline, status: .unavailable)
        #expect(WidgetError.containerNotFound.errorDescription == "Could not access shared container")
        #expect(WidgetError.noQuotesAvailable.errorDescription == "No quotes available in the database")
    }

    @MainActor
    @Test
    func privacyAndPlaceholderRedactionReplacePersonalContentWithTheAppName() throws {
        let personal = Quote(textLatin: "A private passage", author: "Personal author", isUserGenerated: true)
        let entry = RunicQuoteEntry(snapshot: WidgetTimelineEntryData(
            date: self.now, quote: QuoteData(from: personal), script: .elder, font: .noto, theme: .obsidian,
            widgetMode: .daily, widgetStyle: .translationFirst, showsDecorativeGlyphs: true,
        ))
        let view = RunicQuoteWidgetEntryView(entry: entry)
        for reason in [RedactionReasons.privacy, .placeholder] {
            let hidden = try self.image(view.redacted(reason: reason))
            let expected = try self.image(Text("Runatal").redacted(reason: reason))
            #expect(hidden == expected)
            #expect(try self.image(view) != hidden)
            #expect(try self.image(RunicQuoteWidgetEntryView(entry: .placeholder()).redacted(reason: reason)) != hidden)
        }
    }

    @MainActor
    private func image(_ view: some View) throws -> Data {
        try #require(ImageRenderer(content: view.frame(width: 158, height: 158)).uiImage?.pngData())
    }

    private func provider(_ makeService: @escaping @Sendable () throws -> WidgetLibraryService) -> QuoteTimelineProvider {
        let now = self.now
        return QuoteTimelineProvider(
            serviceStore: WidgetTimelineServiceStore(makeService: makeService),
            generator: WidgetTimelineGenerator(now: { now }),
        )
    }

    private func checkFallback(_ timeline: Timeline<RunicQuoteEntry>, status: WidgetEntryStatus) throws {
        #expect(timeline.entries.map(\.date) == [self.now])
        #expect(timeline.policy == .after(self.now.addingTimeInterval(3600)))
        let entry = try #require(timeline.entries.first?.snapshot)
        #expect(entry.status == status)
        #expect(entry.quote == nil)
        #expect(entry.destination == .openApp)
    }
}
