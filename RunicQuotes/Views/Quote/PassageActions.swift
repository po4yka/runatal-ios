//
//  PassageActions.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI
import TipKit

struct PassageActions: View {
    @ObservedObject var viewModel: QuoteViewModel
    let palette: AppThemePalette
    @State private var bookmarkFeedback = false
    @Binding var showShare: Bool
    @Binding var showInspector: Bool
    @EnvironmentObject private var discovery: FeatureDiscoveryController

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Button(action: self.save) {
                Image(systemName: self.viewModel.state.isCurrentQuoteSaved ? "bookmark.fill" : "bookmark")
                    .foregroundStyle(self.viewModel.state.isCurrentQuoteSaved ? self.palette.accent : self.palette.textPrimary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(self.viewModel.state.isCurrentQuoteSaved ? "Remove from Saved" : "Save")
            .accessibilityIdentifier("quote_save_button")
            .accessibilityShowsLargeContentViewer()
            .sensoryFeedback(.success, trigger: self.bookmarkFeedback)

            Button { self.showShare = true } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Share quote")
            .accessibilityIdentifier("quote_share_button")
            .accessibilityShowsLargeContentViewer()

            Button { self.showInspector = true } label: {
                Image(systemName: "magnifyingglass").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .disabled(!self.viewModel.state.isRunicRenderingAvailable)
            .accessibilityLabel("Inspect runes")
            .accessibilityIdentifier("quote_inspect_button")
            .accessibilityShowsLargeContentViewer()
            Spacer(minLength: 0)
            Button(action: self.next) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Next").font(.headline)
                        Image(systemName: "arrow.right")
                    }.fixedSize()
                    Image(systemName: "arrow.right")
                }
                .foregroundStyle(self.palette.accent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Next passage")
            .accessibilityIdentifier("quote_next_button")
            .accessibilityShowsLargeContentViewer()
        }
        .id(self.discovery.refreshID)
        .buttonStyle(.plain)
        .foregroundStyle(self.palette.textPrimary)
        .font(.title3)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.leading, DesignTokens.Spacing.sm)
        .padding(.trailing, DesignTokens.Spacing.xl)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(self.palette.background)
    }

    private func next() {
        Haptics.trigger(.newQuote)
        self.viewModel.onNextQuoteTapped()
        FeatureDiscoveryEvents.homeAdvancedQuote.sendDonation()
        HomeNextQuoteTip().invalidate(reason: .actionPerformed)
        self.discovery.recordHomeQuoteAdvanced()
    }

    private func save() {
        guard let saved = self.viewModel.onToggleSaveTapped() else { return }
        self.bookmarkFeedback.toggle()
        guard saved else { return }
        FeatureDiscoveryEvents.homeSavedQuote.sendDonation()
        HomeSaveQuoteTip().invalidate(reason: .actionPerformed)
        self.discovery.recordHomeQuoteSaved()
    }
}
