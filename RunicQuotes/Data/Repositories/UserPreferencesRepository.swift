//
//  UserPreferencesRepository.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import SwiftData

struct UserPreferencesSnapshot {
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
        var snapshot = UserPreferencesSnapshot(from: preferences)
        for mutation in mutations {
            try mutation.apply(to: &snapshot)
        }
        if preferences.selectedScript != snapshot.selectedScript {
            preferences.selectedScript = snapshot.selectedScript
        }
        if preferences.selectedFont != snapshot.selectedFont {
            preferences.selectedFont = snapshot.selectedFont
        }
        if (preferences.widgetIncludesPersonal == true) != snapshot.widgetIncludesPersonal {
            preferences.widgetIncludesPersonal = snapshot.widgetIncludesPersonal
        }
        if preferences.widgetMode != snapshot.widgetMode {
            preferences.widgetMode = snapshot.widgetMode
        }
        if preferences.selectedCollection != snapshot.selectedCollection {
            preferences.selectedCollection = snapshot.selectedCollection
        }
        if preferences.widgetStyle != snapshot.widgetStyle {
            preferences.widgetStyle = snapshot.widgetStyle
        }
        if preferences.widgetDecorativeGlyphsEnabled != snapshot.widgetDecorativeGlyphsEnabled {
            preferences.widgetDecorativeGlyphsEnabled = snapshot.widgetDecorativeGlyphsEnabled
        }
        if preferences.selectedTheme != snapshot.selectedTheme {
            preferences.selectedTheme = snapshot.selectedTheme
        }
        if preferences.lastUsedPreset != snapshot.lastUsedPreset {
            preferences.lastUsedPreset = snapshot.lastUsedPreset
        }
        if preferences.savedQuoteIDs != snapshot.savedQuoteIDs {
            preferences.savedQuoteIDs = snapshot.savedQuoteIDs
        }
        if preferences.installedPackIDs != snapshot.installedPackIDs {
            preferences.installedPackIDs = snapshot.installedPackIDs
        }
        preferences.dailyReminderEnabled = snapshot.dailyReminderEnabled
        preferences.dailyReminderTime = snapshot.dailyReminderTime
        try context.save()
        if !mutations.isEmpty {
            let affectsWidget = mutations.contains { mutation in
                switch mutation {
                case .toggleSavedQuote, .removeSavedQuote, .dailyReminder: false
                default: true
                }
            }
            NotificationCenter.default.post(name: .preferencesDidChange, object: nil, userInfo: ["affectsWidget": affectsWidget])
        }
        return snapshot
    }
}
