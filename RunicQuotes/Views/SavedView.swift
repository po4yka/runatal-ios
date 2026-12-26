//
//  SavedView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Accessibility
import SwiftUI

/// Filter an existing set of visible passages without loading the library again.
struct SavedView: View {
    @EnvironmentObject private var viewModel: SavedQuotesViewModel
    @State private var bookmarkFeedback = false

    let quotes: [LibraryQuote]
    let palette: AppThemePalette
    var savedOnly = false
    var searchText = ""
    var emptyMessage = "No quotes in this collection"
    var createQuote: (() -> Void)?
    var includeUnsaved: (() -> Void)?
    var resetFilters: (() -> Void)?

    var body: some View {
        let visible = self.viewModel.visibleQuotes(in: self.quotes, savedOnly: self.savedOnly)
        Section {
            if let errorMessage = self.viewModel.state.errorMessage {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(self.palette.error)
                        .accessibilityIdentifier("saved_error_banner")
                    Button(action: self.viewModel.refresh) {
                        Text("Refresh bookmarks").frame(minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                }
            }
            if self.savedOnly, self.viewModel.state.savedIDs == nil {
                if self.viewModel.state.errorMessage == nil { ProgressView("Loading bookmarks") }
            } else if visible.isEmpty {
                if !self.savedOnly || self.viewModel.state.errorMessage == nil {
                    self.emptyState
                        .listRowSeparator(.hidden)
                }
            } else {
                QuoteSearchResultsSectionView(
                    quotes: visible,
                    palette: self.palette,
                    savedIDs: self.viewModel.state.savedIDs,
                    toggleSaved: self.toggleSaved,
                )
            }
        }
        .sensoryFeedback(.success, trigger: self.bookmarkFeedback)
        .onAppear(perform: self.viewModel.refresh)
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
            self.viewModel.refresh()
        }
    }

    private func toggleSaved(_ id: UUID) {
        self.viewModel.toggleSaved(id)
        if let error = self.viewModel.state.errorMessage {
            AccessibilityNotification.Announcement(error).post()
        } else if let ids = self.viewModel.state.savedIDs {
            self.bookmarkFeedback.toggle()
            AccessibilityNotification.Announcement(ids.contains(id) ? "Saved" : "Removed from Saved").post()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !self.searchText.isEmpty {
            ContentUnavailableView {
                Label("No matching passages", systemImage: "magnifyingglass")
            } description: {
                if self.savedOnly {
                    Text("No saved passages match the current filters.")
                } else {
                    Text("Try another author or a shorter phrase.")
                }
            } actions: {
                if self.savedOnly, let includeUnsaved {
                    Button("Include unsaved passages", action: includeUnsaved).buttonStyle(.bordered)
                } else if let resetFilters {
                    Button("Clear filters", action: resetFilters).buttonStyle(.bordered)
                }
            }
        } else if self.savedOnly {
            ContentUnavailableView {
                Label("No saved passages", systemImage: "bookmark")
            } description: {
                Text("Tap a bookmark to save a passage here.")
            } actions: {
                if let resetFilters {
                    Button("Browse library", action: resetFilters).buttonStyle(.bordered)
                }
            }
        } else if let createQuote {
            ContentUnavailableView {
                Label(self.emptyMessage, systemImage: "books.vertical")
            } description: {
                Text("Add a quote or find quote packs in Collections.")
            } actions: {
                Button("New Quote", action: createQuote).buttonStyle(.bordered)
            }
        } else {
            ContentUnavailableView(
                self.emptyMessage,
                systemImage: "books.vertical",
                description: Text("You can restore hidden and recently deleted quotes from the Archive."),
            )
        }
    }

}
