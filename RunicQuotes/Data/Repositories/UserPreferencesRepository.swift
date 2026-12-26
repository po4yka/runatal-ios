//
//  UserPreferencesRepository.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import SwiftData

struct UserPreferencesSnapshot: Equatable {
    var selectedScript: RunicScript = .elder
    var selectedFont: RunicFont = .noto
    var widgetMode: WidgetMode = .daily
    var selectedCollection: QuoteCollection = .all
    var widgetStyle: WidgetStyle = .runeFirst
    var widgetDecorativeGlyphsEnabled = true
    var widgetIncludesPersonal = false
    var selectedTheme: AppTheme = .obsidian
    var lastUsedPreset: ReadingPreset?
    var savedQuoteIDs: Set<UUID> = []
    var installedPackIDs: Set<String> = []
    var dailyReminderEnabled = false
    var dailyReminderTime = DailyReminderTime.morning

    init() {}

    init(from preferences: UserPreferences) {
        self.selectedScript = preferences.selectedScript
        self.selectedFont = preferences.selectedFont
        self.widgetMode = preferences.widgetMode
        self.selectedCollection = preferences.selectedCollection
        self.widgetStyle = preferences.widgetStyle
        self.widgetDecorativeGlyphsEnabled = preferences.widgetDecorativeGlyphsEnabled
        self.widgetIncludesPersonal = preferences.widgetIncludesPersonal == true
        self.selectedTheme = preferences.selectedTheme
        self.lastUsedPreset = preferences.lastUsedPreset
        self.savedQuoteIDs = preferences.savedQuoteIDs
        self.installedPackIDs = preferences.installedPackIDs
        self.dailyReminderEnabled = preferences.dailyReminderEnabled
        self.dailyReminderTime = preferences.dailyReminderTime
    }

    func isQuoteSaved(_ id: UUID) -> Bool {
        self.savedQuoteIDs.contains(id)
    }

    @discardableResult
    mutating func toggleSavedQuote(_ id: UUID) -> Bool {
        if self.savedQuoteIDs.contains(id) {
            self.savedQuoteIDs.remove(id)
            return false
        }

        self.savedQuoteIDs.insert(id)
        return true
    }

    func isPackInstalled(_ id: String) -> Bool {
        self.installedPackIDs.contains(id)
    }

}

protocol UserPreferencesRepository: Sendable {
    func snapshot() throws -> UserPreferencesSnapshot
    @discardableResult
    func apply(_ mutations: [UserPreferencesMutation]) throws -> UserPreferencesSnapshot
}

final class SwiftDataUserPreferencesRepository: UserPreferencesRepository {
    private let modelContainer: ModelContainer

    init(modelContext: ModelContext) {
        self.modelContainer = modelContext.container
    }

    func snapshot() throws -> UserPreferencesSnapshot {
        let context = ModelContext(self.modelContainer)
        context.autosaveEnabled = false
        let preferences = try UserPreferences.getOrCreate(in: context)
        if context.hasChanges {
            try context.save()
        }
        return UserPreferencesSnapshot(from: preferences)
    }

    @discardableResult
    func apply(_ mutations: [UserPreferencesMutation]) throws -> UserPreferencesSnapshot {
        let context = ModelContext(self.modelContainer)
        context.autosaveEnabled = false
        let preferences = try UserPreferences.getOrCreate(in: context)
        let previous = UserPreferencesSnapshot(from: preferences)
        var snapshot = previous
        for mutation in mutations {
            try mutation.apply(to: &snapshot)
        }
        guard previous != snapshot else {
            if context.hasChanges { try context.save() }
            return snapshot
        }
        self.update(preferences, from: previous, to: snapshot)
        try context.save()
        let affectsWidget = previous.selectedScript != snapshot.selectedScript || previous.selectedFont != snapshot.selectedFont
            || previous.widgetMode != snapshot.widgetMode || previous.selectedCollection != snapshot.selectedCollection
            || previous.widgetStyle != snapshot.widgetStyle || previous.widgetIncludesPersonal != snapshot.widgetIncludesPersonal
            || previous.widgetDecorativeGlyphsEnabled != snapshot.widgetDecorativeGlyphsEnabled || previous.selectedTheme != snapshot.selectedTheme
        NotificationCenter.default.post(name: .preferencesDidChange, object: nil, userInfo: ["affectsWidget": affectsWidget])
        return snapshot
    }

    private func update(_ preferences: UserPreferences, from previous: UserPreferencesSnapshot, to snapshot: UserPreferencesSnapshot) {
        if previous.selectedScript != snapshot.selectedScript {
            preferences.selectedScript = snapshot.selectedScript
        }
        if previous.selectedFont != snapshot.selectedFont {
            preferences.selectedFont = snapshot.selectedFont
        }
        if previous.widgetIncludesPersonal != snapshot.widgetIncludesPersonal {
            preferences.widgetIncludesPersonal = snapshot.widgetIncludesPersonal
            preferences.lastUpdated = Date()
        }
        if previous.widgetMode != snapshot.widgetMode {
            preferences.widgetMode = snapshot.widgetMode
        }
        if previous.selectedCollection != snapshot.selectedCollection {
            preferences.selectedCollection = snapshot.selectedCollection
        }
        if previous.widgetStyle != snapshot.widgetStyle {
            preferences.widgetStyle = snapshot.widgetStyle
        }
        if previous.widgetDecorativeGlyphsEnabled != snapshot.widgetDecorativeGlyphsEnabled {
            preferences.widgetDecorativeGlyphsEnabled = snapshot.widgetDecorativeGlyphsEnabled
        }
        if previous.selectedTheme != snapshot.selectedTheme {
            preferences.selectedTheme = snapshot.selectedTheme
        }
        if previous.lastUsedPreset != snapshot.lastUsedPreset {
            preferences.lastUsedPreset = snapshot.lastUsedPreset
        }
        if previous.savedQuoteIDs != snapshot.savedQuoteIDs {
            preferences.savedQuoteIDs = snapshot.savedQuoteIDs
        }
        if previous.installedPackIDs != snapshot.installedPackIDs {
            preferences.installedPackIDs = snapshot.installedPackIDs
        }
        if previous.dailyReminderEnabled != snapshot.dailyReminderEnabled {
            preferences.dailyReminderEnabled = snapshot.dailyReminderEnabled
        }
        if previous.dailyReminderTime != snapshot.dailyReminderTime {
            preferences.dailyReminderTime = snapshot.dailyReminderTime
        }
    }
}
