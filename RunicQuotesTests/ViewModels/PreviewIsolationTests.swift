//
//  PreviewIsolationTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct PreviewIsolationTests {
    @Test
    func previewEditorAndStudioCannotPublishIntoAnotherPreviewLibrary() async throws {
        let editor = CreateEditQuoteViewModel.preview()
        editor.updateQuoteText("Only in the editor preview")
        editor.updateAuthor("Writer")
        editor.save()
        let id = try #require(editor.state.savedQuoteID)
        let studio = TranslationViewModel.preview()
        studio.onAppear()
        studio.updateInputText("Travel")
        studio.saveToLibrary()
        #expect(studio.state.didSave)
        let reader = QuoteViewModel.preview()
        reader.showQuote(withID: id)
        let search = SearchViewModel.preview()
        search.onAppear()
        let archive = ArchiveViewModel.preview()
        archive.onAppear()
        try await #require(TestSupport.eventually {
            !reader.state.isLoading && !search.state.isLoading && !archive.state.isLoading
        })
        #expect(reader.state.currentQuoteID == nil)
        #expect(search.state.filteredQuotes.isEmpty)
        #expect(search.state.errorMessage == nil)
        #expect(!archive.hasArchivedQuotes)
        #expect(archive.state.errorMessage == nil)
    }

    @Test
    func previewWindowsKeepNavigationAndAppearanceChangesLocal() {
        let first = QuoteNavigationCoordinator.preview()
        let second = QuoteNavigationCoordinator.preview()
        let id = UUID()
        first.openQuote(id: id, script: .younger, mode: .daily, collection: .all)
        #expect(second.consumePendingRequest() == nil)
        #expect(first.consumePendingRequest()?.id == id)
        let appearance = ReadingAppearanceController.preview()
        let settings = SettingsViewModel.preview()
        settings.onAppear()
        settings.applyPreset(.cirthLore)
        #expect(settings.state.selectedScript == .cirth)
        #expect(appearance.script == .elder)
        let other = SettingsViewModel.preview()
        other.onAppear()
        #expect(other.state.selectedScript == .elder)
        #expect(other.state.widgetIncludesPersonal == false)
    }

    @Test
    func previewBookmarksAndReminderUseTheInMemoryPreferencesAcrossReopen() async throws {
        let repository = PreviewUserPreferencesRepository.shared
        let original = try repository.snapshot()
        let id = UUID()
        let bookmarks = SavedQuotesViewModel.preview()
        bookmarks.refresh()
        bookmarks.toggleSaved(id)
        let reopened = SavedQuotesViewModel.preview()
        reopened.refresh()
        #expect(reopened.state.savedIDs?.contains(id) == true)
        reopened.toggleSaved(id)
        let reminder = DailyReminderViewModel.preview()
        await reminder.onAppear()
        #expect(await reminder.setEnabled(true))
        let next = DailyReminderViewModel.preview()
        await next.onAppear()
        #expect(next.state.isEnabled)
        #expect(await next.setEnabled(original.dailyReminderEnabled))
        #expect(try repository.snapshot() == original)
    }
}
