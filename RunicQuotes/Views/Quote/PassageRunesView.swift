//
//  PassageRunesView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

struct PassageRunesView: View {
    let state: QuoteUiState
    let palette: AppThemePalette
    @Environment(\.dismiss) private var dismiss

    private var runes: [RuneInfo] {
        RuneInfo.inPassage(self.state.runicText, script: self.state.currentScript)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(self.state.currentScript.displayName) {
                    ForEach(self.runes, id: \.glyph) { rune in
                        NavigationLink {
                            RuneDetailView(rune: rune, showsSettings: false)
                        } label: {
                            HStack(spacing: DesignTokens.Spacing.md) {
                                Text(rune.glyph)
                                    .runicTextStyle(script: rune.script, font: self.state.currentFont)
                                    .frame(minWidth: 44)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                                    Text(rune.name).font(DesignTokens.Typography.sectionTitle)
                                    Text(rune.meaning).font(.subheadline).foregroundStyle(self.palette.textSecondary)
                                }
                            }
                            .padding(.vertical, DesignTokens.Spacing.xs)
                        }
                        .accessibilityIdentifier("inspect_\(rune.id)")
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if self.runes.isEmpty {
                    ContentUnavailableView("No catalogued runes", systemImage: "character.magnify")
                }
            }
            .foregroundStyle(self.palette.textPrimary)
            .background(self.palette.background.ignoresSafeArea())
            .navigationTitle("Runes in this passage")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { self.dismiss() }.accessibilityIdentifier("inspector_done")
                    }
                }
        }
    }
}
