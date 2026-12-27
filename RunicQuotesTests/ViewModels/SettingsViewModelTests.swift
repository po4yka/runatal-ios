//
//  SettingsViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.02.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct SettingsViewModelTests {
    @Test
    func widgetPreviewUsesTheSelectedCollectionAfterASettingChanges() {
        let repository = TestPreferencesRepository()
        var preferences = UserPreferencesSnapshot()
        preferences.selectedCollection = .stoic
        repository.snapshotResult = .success(preferences)
        let viewModel = SettingsViewModel(preferencesRepository: repository)
        viewModel.onAppear()
        #expect(viewModel.state.selectedCollection == .stoic)

        viewModel.updateWidgetMode(.random)
        #expect(viewModel.state.selectedCollection == .stoic)
    }

    @Test
    func applyPresetUpdatesScriptFontAndLastUsedPreset() async throws {
        let (viewModel, context) = try makeViewModel()
        viewModel.onAppear()

        #expect(await TestSupport.eventually { !viewModel.state.isLoading })

        viewModel.applyPreset(.youngerCarved)

        #expect(viewModel.state.selectedScript == .younger)
        #expect(viewModel.state.selectedFont == .babelstone)
        #expect(viewModel.canRestoreLastPreset)
        #expect(try UserPreferences.getOrCreate(in: context).lastUsedPreset == .youngerCarved)
    }

    @Test
    func restoreLastUsedPresetRestoresPreviousCombination() async throws {
        let (viewModel, _) = try makeViewModel()
        viewModel.onAppear()

        #expect(await TestSupport.eventually { !viewModel.state.isLoading })

        viewModel.applyPreset(.cirthLore)
        viewModel.updateScript(.elder)
        viewModel.updateFont(.noto)

        #expect(viewModel.state.selectedScript == .elder)
        #expect(viewModel.state.selectedFont == .noto)

        viewModel.restoreLastUsedPreset()

        #expect(viewModel.state.selectedScript == .cirth)
        #expect(viewModel.state.selectedFont == .cirth)
    }

    @Test
    func resetToDefaultsRestoresDefaultSettings() async throws {
        let (viewModel, _) = try makeViewModel()
        viewModel.onAppear()

        #expect(await TestSupport.eventually { !viewModel.state.isLoading })

        viewModel.applyPreset(.youngerCarved)
        viewModel.updateTheme(.nordicDawn)
        viewModel.updateWidgetMode(.random)
        #expect(!viewModel.isAtDefaults)

        viewModel.resetToDefaults()

        #expect(viewModel.state.selectedScript == .elder)
        #expect(viewModel.state.selectedFont == .noto)
        #expect(viewModel.state.selectedTheme == .obsidian)
        #expect(viewModel.state.widgetMode == .daily)
        #expect(viewModel.isAtDefaults)
    }

    @Test
    func themeChangePreservesLibraryChangesMadeAfterSettingsLoaded() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let viewModel = SettingsViewModel(preferencesRepository: repository)
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        let quoteID = UUID()
        try QuotePackInstaller(modelContext: context).install(packID: "havamal")
        try repository.apply([.toggleSavedQuote(quoteID)])
        viewModel.updateTheme(.nordicDawn)
        let snapshot = try repository.snapshot()
        #expect(snapshot.savedQuoteIDs == [quoteID])
        #expect(snapshot.installedPackIDs == ["havamal"])
        #expect(snapshot.selectedTheme == .nordicDawn)
    }

    @Test
    func failedWritesKeepTheConfirmedStateAndAllowRetry() {
        let repository = TestPreferencesRepository()
        let viewModel = SettingsViewModel(preferencesRepository: repository)
        viewModel.onAppear()
        repository.saveResult = .failure(TestError(message: "Store unavailable"))
        viewModel.updateScript(.cirth)
        viewModel.updateFont(.babelstone)
        viewModel.applyPreset(.youngerCarved)
        viewModel.updateTheme(.nordicDawn)
        viewModel.updateWidgetMode(.random)
        viewModel.updateWidgetStyle(.translationFirst)
        viewModel.updateWidgetDecorativeGlyphsEnabled(false)

        #expect(viewModel.isAtDefaults)
        #expect(!viewModel.canRestoreLastPreset)
        #expect(viewModel.state.errorMessage == "Failed to save preferences: The operation could not be completed. Please try again.")
        viewModel.dismissError()
        #expect(viewModel.state.errorMessage == nil)
        repository.saveResult = .success(())
        viewModel.applyPreset(.cirthLore)
        #expect(viewModel.state.selectedScript == .cirth)

        repository.saveResult = .failure(TestError(message: "Reset failed"))
        viewModel.resetToDefaults()
        #expect(viewModel.state.selectedScript == .cirth)
        #expect(viewModel.state.selectedFont == .cirth)
        #expect(viewModel.state.errorMessage != nil)
        repository.saveResult = .success(())
        viewModel.resetToDefaults()
        #expect(viewModel.state.errorMessage == nil)
        #expect(viewModel.isAtDefaults)
    }

    private func makeViewModel() throws -> (SettingsViewModel, ModelContext) {
        let context = try TestSupport.makeModelContext()
        return (
            SettingsViewModel(preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: context)),
            context,
        )
    }
}

extension SettingsViewModelTests {
    @Test
    func retryAfterReadFailureLoadsConsentedWidgetStateAndResetRevokesIt() throws {
        let repository = TestPreferencesRepository()
        let model = SettingsViewModel(preferencesRepository: repository)
        repository.snapshotResult = .failure(TestError(message: "Private detail"))
        model.onAppear()
        #expect(!model.state.isLoading)
        let message = try #require(model.state.errorMessage)
        #expect(!message.contains("Private detail"))
        #expect(!model.state.widgetIncludesPersonal)
        var snapshot = UserPreferencesSnapshot()
        snapshot.widgetIncludesPersonal = true
        repository.snapshotResult = .success(snapshot)
        model.onAppear()
        #expect(model.state.errorMessage == nil)
        #expect(!model.isAtDefaults)
        #expect(model.state.widgetIncludesPersonal)
        model.resetToDefaults()
        #expect(model.isAtDefaults)
        #expect(try !repository.snapshot().widgetIncludesPersonal)
        repository.saveResult = .failure(TestError(message: "Store offline"))
        model.updateWidgetIncludesPersonal(true)
        #expect(!model.state.widgetIncludesPersonal)
        #expect(model.state.errorMessage != nil)
        repository.saveResult = .success(())
        model.updateWidgetIncludesPersonal(true)
        #expect(model.state.widgetIncludesPersonal)
        #expect(model.state.errorMessage == nil)
    }

    @Test
    func switchingScriptsRecomputesPreviewAndRejectsIncompatibleFontsBeforeSaving() {
        let repository = TestPreferencesRepository()
        let model = SettingsViewModel(preferencesRepository: repository)
        model.onAppear()
        model.restoreLastUsedPreset()
        #expect(repository.saveCalls.isEmpty)
        #expect(model.availableFonts == [.noto, .babelstone])
        let elder = model.livePreviewRunicText
        model.updateScript(.cirth)
        #expect(model.availableFonts == [.cirth])
        #expect(model.currentFontName == "RunatalCirth-Regular")
        #expect(model.state.selectedFont == .cirth)
        #expect(model.livePreviewRunicText != elder)
        model.updateFont(.noto)
        #expect(repository.saveCalls.count == 1)
        #expect(model.state.selectedFont == .cirth)
        #expect(model.state.errorMessage?.contains(RunicFont.noto.displayName) == true)
        model.updateScript(.younger)
        #expect(model.state.errorMessage == nil)
        #expect(model.availableFonts.contains(model.state.selectedFont))
        #expect(model.recommendedPresets == ReadingPreset.allCases)
        for preset in model.recommendedPresets {
            let glyphs = RunicTransliterator.transliterate(preset.previewLatinText, to: preset.script).glyphOutput
            #expect(model.presetPreviewRunicText(for: preset) == glyphs)
        }
    }
}
