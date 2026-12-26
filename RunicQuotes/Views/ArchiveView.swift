//
//  ArchiveView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Accessibility
import SwiftUI

struct ArchiveView: View {
    @StateObject private var viewModel: ArchiveViewModel
    @State private var pendingErase: QuoteRecord?
    @State private var feedback: Feedback?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    private struct Feedback {
        let id: UUID
        let message: String
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    init(viewModel: ArchiveViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollViewReader { proxy in
            self.archiveList
                .onChange(of: self.viewModel.state.errorMessage) { _, error in
                    guard let error else { return }
                    self.feedback = nil
                    proxy.scrollTo("archiveHeader", anchor: .top)
                    AccessibilityNotification.Announcement(error).post()
                }
        }
        .safeAreaInset(edge: .bottom) {
            if let feedback {
                Label(feedback.message, systemImage: "checkmark")
                    .foregroundStyle(self.palette.accent)
                    .padding(DesignTokens.Spacing.md)
                    .frame(maxWidth: .infinity)
                    .background(self.palette.background)
            }
        }
        .navigationTitle("Archive")
        .onReceive(NotificationCenter.default.publisher(for: .libraryDidChange).receive(on: RunLoop.main)) { _ in
            self.viewModel.onAppear()
        }
        .task { self.viewModel.onAppear() }
        .task(id: self.feedback?.id) {
            guard let feedback else { return }
            AccessibilityNotification.Announcement(feedback.message).post()
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self.feedback = nil
        }
        .onChange(of: self.viewModel.state.archivedQuotes) { _, rows in
            if let pendingErase, !rows.contains(pendingErase) { self.pendingErase = nil }
        }
        .alert("Erase this quote permanently?", item: self.$pendingErase) { quote in
            Button("Erase", role: .destructive) {
                Task {
                    if await self.viewModel.eraseQuote(quote) {
                        self.feedback = Feedback(id: quote.id, message: "Quote erased")
                    }
                }
            }
            .accessibilityIdentifier("archive_confirm_erase")
            Button("Cancel", role: .cancel) {}
        } message: { quote in
            Text("You can’t undo this action.\n\n“\(self.excerpt(quote.textLatin))”\n\(self.excerpt(quote.author))")
        }
    }

    private var archiveList: some View {
        let rows = self.viewModel.filteredQuotes
        return List {
            self.header
                .id("archiveHeader")
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if self.viewModel.state.isLoading, !self.viewModel.hasArchivedQuotes {
                ProgressView("Loading archive")
                    .listRowBackground(Color.clear)
            } else if rows.isEmpty, self.viewModel.state.errorMessage == nil {
                self.emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(rows) { quote in
                    self.row(quote)
                }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(self.palette.separator)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(self.palette.background)
    }

    private func excerpt(_ text: String) -> String {
        let prefix = text.prefix(240)
        return prefix.endIndex == text.endIndex ? text : String(prefix) + "…"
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
                Text("Runatal clears deleted quotes when the library opens after 30 days.")
                    .font(.subheadline)
                    .foregroundStyle(self.palette.textSecondary)
            }

            if let error = self.viewModel.state.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(self.palette.error)
                    .accessibilityIdentifier("archive_error_banner")
                Button(action: self.viewModel.onAppear) {
                    Text("Refresh archive").frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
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

            if let deleted = quote.deletedAt, let expiry = Calendar.current.date(byAdding: .day, value: 30, to: deleted) {
                Text("Deleted on \(deleted.formatted(date: .abbreviated, time: .omitted)). Eligible for removal on \(expiry.formatted(date: .abbreviated, time: .omitted)).")
                    .font(.footnote).foregroundStyle(self.palette.textSecondary)
            }
            QuoteListRow(palette: self.palette, quoteText: quote.textLatin, author: quote.author)

            if self.viewModel.state.pendingActionIDs.contains(quote.id) {
                ProgressView("Updating archive")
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
        let excerpt = String(quote.textLatin.prefix(60))
        Button {
            Task {
                if await self.viewModel.restoreQuote(quote.id) {
                    self.feedback = Feedback(id: quote.id, message: "Restored to Library")
                }
            }
        } label: {
            Label(quote.isDeleted ? "Restore" : "Unhide", systemImage: quote.isDeleted ? "arrow.uturn.backward" : "eye")
                .frame(minHeight: 44)
        }
        .accessibilityValue(excerpt)
        .accessibilityIdentifier("archive_restore_\(quote.id.uuidString)")

        if quote.isDeleted {
            Button {
                self.pendingErase = quote
            } label: {
                Label("Erase", systemImage: "trash")
                    .frame(minHeight: 44)
            }
            .tint(self.palette.error)
            .accessibilityValue(excerpt)
            .accessibilityHint("Asks for confirmation before permanently erasing the quote.")
            .accessibilityIdentifier("archive_erase_\(quote.id.uuidString)")
        }
    }
}

#Preview {
    NavigationStack { ArchiveView(viewModel: ArchiveViewModel.preview()) }
}
