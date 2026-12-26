//
//  QuoteSearchResultsSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Accessibility
import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// Shared by search, collections and installed packs. A bookmark never opens the passage.
struct QuoteSearchResultsSectionView: View {
    let quotes: [LibraryQuote]
    let palette: AppThemePalette
    let savedIDs: Set<UUID>?
    let toggleSaved: (UUID) -> Void

    var body: some View {
        ForEach(self.quotes) { quote in
            let saved = self.savedIDs?.contains(quote.id) == true
            HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
                NavigationLink(value: LibraryPassage(id: quote.id)) {
                    QuoteListRow(palette: self.palette, quoteText: quote.textLatin, author: quote.author)
                        .lineLimit(6)
                        .contentShape(.rect)
                }
                .navigationLinkIndicatorVisibility(.hidden)
                .buttonStyle(.plain)
                .accessibilityLabel("\(quote.textLatin), \(quote.author)")
                .accessibilityIdentifier("open_quote_\(quote.id.uuidString)")

                Button {
                    self.toggleSaved(quote.id)
                } label: {
                    Label(saved ? "Remove from Saved" : "Save", systemImage: saved ? "bookmark.fill" : "bookmark")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .foregroundStyle(saved ? self.palette.accent : self.palette.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(self.savedIDs == nil)
                .accessibilityValue("\(String(quote.textLatin.prefix(60))), \(String(quote.author.prefix(40)))")
                .accessibilityIdentifier("library_bookmark_\(quote.id.uuidString)")
            }
            .padding(.vertical, DesignTokens.Spacing.sm)
            .contextMenu { self.actions(for: quote, saved: saved) }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) { self.actions(for: quote, saved: saved) }
        }
    }

    @ViewBuilder
    private func actions(for quote: LibraryQuote, saved: Bool) -> some View {
        Button("Copy", systemImage: "doc.on.doc") {
            let text = SavedQuotesViewModel.copyQuoteText(quote)
            #if canImport(UIKit)
                UIPasteboard.general.string = text
            #elseif canImport(AppKit)
                NSPasteboard.general.clearContents()
                guard NSPasteboard.general.setString(text, forType: .string) else {
                    AccessibilityNotification.Announcement("Couldn’t copy the quote").post()
                    return
                }
            #endif
            AccessibilityNotification.Announcement("Copied").post()
        }
        Button(saved ? "Remove from Saved" : "Save", systemImage: saved ? "bookmark.slash" : "bookmark") {
            self.toggleSaved(quote.id)
        }
        .tint(self.palette.accent)
        .disabled(self.savedIDs == nil)
    }
}
