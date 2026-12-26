//
//  SettingsViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 07.10.25.
//

import Combine
import Foundation
import SwiftData
import SwiftUI

/// ViewModel for the settings screen
@MainActor
final class SettingsViewModel: ObservableObject {
    // MARK: - State

    struct State {
        var selectedScript: RunicScript = .elder
        var selectedFont: RunicFont = .noto
        var selectedCollection: QuoteCollection = .all
        var widgetMode: WidgetMode = .daily
        var widgetStyle: WidgetStyle = .runeFirst
        var widgetIncludesPersonal = false
        var widgetDecorativeGlyphsEnabled: Bool = true
        var selectedTheme: AppTheme = .obsidian
        var lastUsedPreset: ReadingPreset?
        var errorMessage: String?
        var isLoading: Bool = false
    }

    @Published private(set) var state = State()

    // MARK: - Dependencies

    private let preferencesRepository: any UserPreferencesRepository

    // MARK: - Computed Properties

    /// Get available fonts for the current script
    var availableFonts: [RunicFont] {
        RunicFont.allCases.filter { font in
            font.isCompatible(with: self.state.selectedScript)
        }
    }

    /// Get the current font name for display
    var currentFontName: String {
        RunicFontConfiguration.fontName(for: self.state.selectedScript, font: self.state.selectedFont)
    }

    /// Curated presets for quick setup.
    var recommendedPresets: [ReadingPreset] {
        ReadingPreset.allCases
    }

    /// Static text used for the live preview panel.
    var livePreviewLatinText: String {
        "Fortune favors the bold."
    }

    /// Runic transliteration for the live preview panel.
    var livePreviewRunicText: String {
        RunicTransliterator.transliterate(self.livePreviewLatinText, to: self.state.selectedScript).glyphOutput
    }

    /// Whether reset action should be active.
    var isAtDefaults: Bool {
        self.state.selectedScript == .elder &&
            self.state.selectedFont == .noto &&
            self.state.widgetMode == .daily &&
            self.state.widgetStyle == .runeFirst &&
            !self.state.widgetIncludesPersonal &&
            self.state.widgetDecorativeGlyphsEnabled &&
            self.state.selectedTheme == .obsidian
    }

    /// Whether last preset restore action can run.
    var canRestoreLastPreset: Bool {
        self.state.lastUsedPreset != nil
    }

    // MARK: - Initialization

    init(preferencesRepository: any UserPreferencesRepository) {
        self.preferencesRepository = preferencesRepository
    }

    // MARK: - Public API

    /// Load preferences when view appears
    func onAppear() {
        self.state.isLoading = true
        do {
            try self.publish(self.preferencesRepository.snapshot())
        } catch {
            self.state.errorMessage = "Failed to load preferences: \(error.localizedDescription)"
            self.state.isLoading = false
        }
    }

    func dismissError() {
        self.state.errorMessage = nil
    }

    /// Update the selected script
    func updateScript(_ script: RunicScript) {
        self.savePreferences([.script(script)])
    }

    /// Update the selected font
    func updateFont(_ font: RunicFont) {
        guard font.isCompatible(with: self.state.selectedScript) else {
            self.state.errorMessage = "\(font.displayName) is not compatible with \(self.state.selectedScript.displayName)"
            return
        }

        self.savePreferences([.font(font)])
    }

    func updateWidgetIncludesPersonal(_ enabled: Bool) { self.savePreferences([.widgetIncludesPersonal(enabled)]) }

    /// Update widget mode
    func updateWidgetMode(_ mode: WidgetMode) {
        self.savePreferences([.widgetMode(mode)])
    }

    /// Update widget visual style.
    func updateWidgetStyle(_ style: WidgetStyle) {
        self.savePreferences([.widgetStyle(style)])
    }

    /// Toggle decorative glyph identity elements in widgets.
    func updateWidgetDecorativeGlyphsEnabled(_ isEnabled: Bool) {
        self.savePreferences([.decorativeGlyphs(isEnabled)])
    }

    /// Update visual theme
    func updateTheme(_ theme: AppTheme) {
        self.savePreferences([.theme(theme)])
    }

    /// Apply a curated script/font preset.
    func applyPreset(_ preset: ReadingPreset) {
        self.savePreferences([.preset(preset)])
    }

    /// Restore the most recently used preset.
    func restoreLastUsedPreset() {
        guard let preset = state.lastUsedPreset else { return }
        self.applyPreset(preset)
    }

    /// Reset settings to default values.
    func resetToDefaults() {
        self.savePreferences([.resetReadingSettings])
    }

    /// Preview text for a specific preset card.
    func presetPreviewRunicText(for preset: ReadingPreset) -> String {
        RunicTransliterator.transliterate(preset.previewLatinText, to: preset.script).glyphOutput
    }

    // MARK: - Private Methods

    private func savePreferences(_ mutations: [UserPreferencesMutation]) {
        do {
            try self.publish(self.preferencesRepository.apply(mutations))
        } catch {
            self.state.errorMessage = "Failed to save preferences: \(error.localizedDescription)"
        }
    }

    private func publish(_ preferences: UserPreferencesSnapshot) {
        self.state = State(
            selectedScript: preferences.selectedScript,
            selectedFont: preferences.selectedFont,
            selectedCollection: preferences.selectedCollection,
            widgetMode: preferences.widgetMode,
            widgetStyle: preferences.widgetStyle,
            widgetIncludesPersonal: preferences.widgetIncludesPersonal,
            widgetDecorativeGlyphsEnabled: preferences.widgetDecorativeGlyphsEnabled,
            selectedTheme: preferences.selectedTheme,
            lastUsedPreset: preferences.lastUsedPreset,
        )
        UserDefaults.standard.set(preferences.selectedTheme.rawValue, forKey: AppConstants.selectedThemeStorageKey)
    }
}

// MARK: - Preview Helper

extension SettingsViewModel {
    /// Create a view model for SwiftUI previews
    static func preview() -> SettingsViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return SettingsViewModel(
            preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: container.mainContext),
        )
    }
}
