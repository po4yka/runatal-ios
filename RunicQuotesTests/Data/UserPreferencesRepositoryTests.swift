//
//  UserPreferencesRepositoryTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@Suite(.serialized, .tags(.repository))
struct UserPreferencesRepositoryTests {
    @Test
    func snapshotRoundTripsSavedState() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)

        var snapshot = UserPreferencesSnapshot()
        snapshot.selectedScript = .cirth
        snapshot.selectedFont = .cirth
        snapshot.widgetMode = .random
        snapshot.selectedCollection = .stoic
        snapshot.widgetStyle = .translationFirst
        snapshot.widgetDecorativeGlyphsEnabled = false
        snapshot.selectedTheme = .nordicDawn
        snapshot.lastUsedPreset = .cirthLore
        snapshot.savedQuoteIDs = [UUID(), UUID()]
        snapshot.installedPackIDs = ["stoic-pack", "tolkien-pack"]

        let preferences = UserPreferences()
        preferences.installedPackIDs = snapshot.installedPackIDs
        context.insert(preferences)
        try context.save()
        try repository.apply([
            .script(snapshot.selectedScript), .font(snapshot.selectedFont), .widgetMode(snapshot.widgetMode),
            .collection(snapshot.selectedCollection), .widgetStyle(snapshot.widgetStyle),
            .decorativeGlyphs(snapshot.widgetDecorativeGlyphsEnabled), .theme(snapshot.selectedTheme),
            .preset(.cirthLore),
        ] + snapshot.savedQuoteIDs.map(UserPreferencesMutation.toggleSavedQuote))
        let restored = try repository.snapshot()

        #expect(restored.selectedScript == .cirth)
        #expect(restored.selectedFont == .cirth)
        #expect(restored.widgetMode == .random)
        #expect(restored.selectedCollection == .stoic)
        #expect(restored.widgetStyle == .translationFirst)
        #expect(!restored.widgetDecorativeGlyphsEnabled)
        #expect(restored.selectedTheme == .nordicDawn)
        #expect(restored.lastUsedPreset == .cirthLore)
        #expect(restored.savedQuoteIDs == snapshot.savedQuoteIDs)
        #expect(restored.installedPackIDs == snapshot.installedPackIDs)
    }

    @Test
    func redundantMutationsLeaveTheStoredTimestampAndReminderUntouched() throws {
        let context = try TestSupport.makeModelContext()
        let preferences = UserPreferences()
        let date = Date(timeIntervalSince1970: 12)
        preferences.lastUpdated = date
        context.insert(preferences)
        try context.save()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let original = try repository.snapshot()
        let id = UUID()
        let result = try repository.apply([.toggleSavedQuote(id), .toggleSavedQuote(id), .theme(original.selectedTheme)])
        #expect(original == result)
        let stored = try #require(ModelContext(context.container).fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(stored.lastUpdated == date)
        #expect(stored.dailyReminderEnabledRaw == preferences.dailyReminderEnabledRaw)
    }

    @Test
    func independentActionsPreserveBookmarksPacksAndOtherSettings() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let quoteID = UUID()
        _ = try repository.snapshot()
        try QuotePackInstaller(modelContext: context).install(packID: "havamal")
        try repository.apply([.toggleSavedQuote(quoteID), .collection(.stoic)])
        let result = try repository.apply([.theme(.nordicDawn)])
        #expect(result.savedQuoteIDs == [quoteID])
        #expect(result.installedPackIDs == ["havamal"])
        #expect(result.selectedCollection == .stoic)
        #expect(result.selectedTheme == .nordicDawn)
        try repository.apply([.removeSavedQuote(quoteID)])
        try repository.apply([.removeSavedQuote(quoteID)])
        #expect(try repository.snapshot().savedQuoteIDs.isEmpty)
    }

    @Test
    func resettingReadingSettingsPreservesInstalledPacksAcrossContexts() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        try repository.apply([.preset(.cirthLore)])
        try QuotePackInstaller(modelContext: context).install(packID: "havamal")
        let reset = try repository.apply([.resetReadingSettings])
        #expect(reset.selectedScript == .elder)
        #expect(reset.installedPackIDs == ["havamal"])
        let reopened = SwiftDataUserPreferencesRepository(modelContext: ModelContext(context.container))
        #expect(try reopened.snapshot().installedPackIDs == reset.installedPackIDs)
    }

    @Test
    func invalidMutationDoesNotSaveEarlierChangesOrUnrelatedPendingWork() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        try repository.apply([.theme(.obsidian)])
        context.insert(Quote(textLatin: "Pending user work", author: "Audit"))
        #expect(throws: UserPreferencesMutationError.self) {
            try repository.apply([.theme(.nordicDawn), .font(.cirth)])
        }
        #expect(try repository.snapshot().selectedTheme == .obsidian)
        let independent = ModelContext(context.container)
        #expect(try independent.fetchCount(FetchDescriptor<Quote>()) == 0)
        #expect(context.hasChanges)
    }

}

extension UserPreferencesRepositoryTests {
    @Test(arguments: [true, false])
    func legacyDuplicateRowsMergeMembershipAndResolveTiesByIdentity(equalTimestamps: Bool) throws {
        let context = try TestSupport.makeModelContext()
        let first = UserPreferences()
        let second = UserPreferences()
        first.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        second.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        first.singletonKey = nil
        second.singletonKey = nil
        first.selectedTheme = .parchment
        second.selectedTheme = .nordicDawn
        let saved = UUID()
        let other = UUID()
        first.savedQuoteIDs = [saved]
        second.savedQuoteIDs = [other]
        first.installedPackIDs = ["sagas"]
        second.installedPackIDs = ["poems"]
        first.lastUpdated = Date(timeIntervalSince1970: 20)
        second.lastUpdated = Date(timeIntervalSince1970: equalTimestamps ? 20 : 30)
        context.insert(second)
        context.insert(first)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<UserPreferences>()) == 2)

        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let merged = try repository.snapshot()
        #expect(merged.selectedTheme == (equalTimestamps ? .parchment : .nordicDawn))
        #expect(merged.savedQuoteIDs == [saved, other])
        #expect(merged.installedPackIDs == ["poems", "sagas"])
        let verification = ModelContext(context.container)
        let rows = try verification.fetch(FetchDescriptor<UserPreferences>())
        #expect(rows.count == 1)
        let survivor = try #require(rows.first)
        #expect(survivor.id == (equalTimestamps ? first.id : second.id))
        #expect(survivor.singletonKey == "user-preferences")
        #expect(survivor.installedPackIDsRaw == "poems,sagas")
        #expect(try repository.snapshot() == merged)
    }

    @Test
    func readingResetRevokesWidgetConsentButKeepsLibraryReminderAndLastPreset() throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let id = UUID()
        let time = try DailyReminderTime(hour: 23, minute: 59)
        try repository.apply([
            .preset(.cirthLore), .theme(.parchment), .collection(.tolkien), .widgetMode(.random),
            .widgetStyle(.translationFirst), .widgetIncludesPersonal(true), .decorativeGlyphs(false),
            .toggleSavedQuote(id), .dailyReminder(enabled: true, time: time),
        ])
        let before = try repository.snapshot()
        #expect(before.widgetIncludesPersonal)
        #expect(before.dailyReminderTime == time)
        #expect(before.dailyReminderEnabled)
        var expected = UserPreferencesSnapshot()
        expected.selectedCollection = .tolkien
        expected.lastUsedPreset = .cirthLore
        expected.savedQuoteIDs = [id]
        expected.dailyReminderEnabled = true
        expected.dailyReminderTime = time
        #expect(try repository.apply([.resetReadingSettings]) == expected)
        #expect(try repository.snapshot() == expected)
    }
}
