//
//  SavedView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

/// Filter an existing set of visible passages without loading the library again.
struct SavedView: View {
    @EnvironmentObject private var viewModel: SavedQuotesViewModel

    let quotes: [QuoteRecord]
    let palette: AppThemePalette
    var savedOnly = false
    var searchText = ""
    var emptyMessage = "No quotes in this collection"
    var resetFilters: (() -> Void)?

    var body: some View {
        let visible = self.viewModel.visibleQuotes(in: self.quotes, savedOnly: self.savedOnly)
        Section {
            if let errorMessage = self.viewModel.state.errorMessage {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text(errorMessage)
                        .foregroundStyle(self.palette.error)
                        .accessibilityIdentifier("saved_error_banner")
                    Button("Refresh bookmarks", action: self.viewModel.refresh).buttonStyle(.borderless)
                }
            }
            if self.savedOnly, self.viewModel.state.savedIDs == nil {
                if self.viewModel.state.errorMessage == nil { ProgressView("Loading bookmarks") }
            } else if visible.isEmpty {
                self.emptyState
                    .listRowSeparator(.hidden)
            } else {
                QuoteSearchResultsSectionView(
                    quotes: visible,
                    palette: self.palette,
                    savedIDs: self.viewModel.state.savedIDs,
                    toggleSaved: self.viewModel.toggleSaved,
                )
            }
        }
        .onAppear(perform: self.viewModel.refresh)
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
            self.viewModel.refresh()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !self.searchText.isEmpty {
            ContentUnavailableView {
                Label("No matching passages", systemImage: "magnifyingglass")
            } description: {
                Text("Try another author or a shorter phrase.")
            } actions: {
                if let resetFilters {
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
        } else {
            ContentUnavailableView(self.emptyMessage, systemImage: "books.vertical")
        }
    }

}
