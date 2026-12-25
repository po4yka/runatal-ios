//
//  ArchiveView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

struct ArchiveView: View {
    @StateObject private var viewModel: ArchiveViewModel
    @State private var pendingErase: QuoteRecord?
    @State private var restoredID: UUID?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    init(viewModel: ArchiveViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        List {
            self.header
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if self.viewModel.state.isLoading, !self.viewModel.hasArchivedQuotes {
                ProgressView("Loading archive")
                    .listRowBackground(Color.clear)
            } else if self.viewModel.filteredQuotes.isEmpty, self.viewModel.state.errorMessage == nil {
                self.emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(self.viewModel.filteredQuotes) { quote in
                    self.row(quote)
                }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(self.palette.separator)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(self.palette.background)
        .navigationTitle("Archive")
        .onReceive(NotificationCenter.default.publisher(for: .libraryDidChange).receive(on: RunLoop.main)) { _ in
            self.viewModel.onAppear()
        }
        .task { self.viewModel.onAppear() }
        .task(id: self.restoredID) {
            guard self.restoredID != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self.restoredID = nil
        }
        .alert("Erase this quote permanently?", isPresented: self.showingEraseAlert, presenting: self.pendingErase) { quote in
            Button("Erase", role: .destructive) {
                Task { _ = await self.viewModel.eraseQuote(quote.id) }
            }
            .accessibilityIdentifier("archive_confirm_erase")
            Button("Cancel", role: .cancel) {}
        } message: { quote in
            Text("You can’t undo this action.\n\n“\(self.excerpt(quote.textLatin))”\n\(self.excerpt(quote.author))")
        }
    }

    private func excerpt(_ text: String) -> String {
        let prefix = text.prefix(240)
        return prefix.endIndex == text.endIndex ? text : String(prefix) + "…"
    }

    private var showingEraseAlert: Binding<Bool> {
        Binding(
            get: { self.pendingErase != nil },
            set: { if !$0 { self.pendingErase = nil } },
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            LibraryFilterPicker(
                title: "Show quotes",
                selection: Binding(get: { self.viewModel.state.selectedFilter }, set: self.viewModel.updateFilter),
            ) {
                ForEach(ArchiveFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .accessibilityIdentifier("archive_filter")

            if self.viewModel.state.selectedFilter != .hidden {
                Text("Deleted quotes are removed after 30 days.")
                    .font(.subheadline)
                    .foregroundStyle(self.palette.textSecondary)
            }

            if let error = self.viewModel.state.errorMessage {
                Text(error)
                    .foregroundStyle(self.palette.error)
                    .accessibilityIdentifier("archive_error_banner")
                if !self.viewModel.hasArchivedQuotes {
                    Button("Try again", action: self.viewModel.onAppear).buttonStyle(.borderless)
                }
            } else if self.restoredID != nil {
                Label("Restored to Library", systemImage: "checkmark")
                    .foregroundStyle(self.palette.accent)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    @ViewBuilder
    private var emptyState: some View {
        switch self.viewModel.state.selectedFilter {
        case .all:
            ContentUnavailableView("Archive is empty", systemImage: "archivebox", description: Text("Quotes you hide or delete appear here."))
        case .hidden:
            ContentUnavailableView("No hidden quotes", systemImage: "eye.slash")
        case .deleted:
            ContentUnavailableView("No deleted quotes", systemImage: "trash")
        }
    }

    private func row(_ quote: QuoteRecord) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(quote.isDeleted ? "Deleted" : "Hidden")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(self.palette.textSecondary)

            QuoteListRow(palette: self.palette, quoteText: quote.textLatin, author: quote.author)

            if self.viewModel.state.pendingActionIDs.contains(quote.id) {
                ProgressView()
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DesignTokens.Spacing.xl) { self.actions(for: quote) }
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) { self.actions(for: quote) }
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !self.viewModel.state.pendingActionIDs.contains(quote.id) {
                self.actions(for: quote)
            }
        }
    }

    @ViewBuilder
    private func actions(for quote: QuoteRecord) -> some View {
        Button {
            Task {
                if await self.viewModel.restoreQuote(quote.id) {
                    self.restoredID = quote.id
                }
            }
        } label: {
            Label(quote.isDeleted ? "Restore" : "Unhide", systemImage: quote.isDeleted ? "arrow.uturn.backward" : "eye")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("archive_restore_\(quote.id.uuidString)")

        if quote.isDeleted {
            Button {
                self.pendingErase = quote
            } label: {
                Label("Erase", systemImage: "trash")
                    .frame(minHeight: 44)
            }
            .tint(self.palette.error)
            .accessibilityIdentifier("archive_erase_\(quote.id.uuidString)")
        }
    }
}

#Preview {
    NavigationStack { ArchiveView(viewModel: ArchiveViewModel.preview()) }
}
