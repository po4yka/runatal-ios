//
//  ReadingSearchField.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

/// At accessibility sizes the navigation bar can clip both the search prompt and the query.
struct ReadingSearchField: View {
    @Binding var text: String
    let prompt: LocalizedStringKey
    let palette: AppThemePalette
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.prompt)
                .font(.footnote)
                .foregroundStyle(self.palette.textSecondary)
                .accessibilityHidden(true)
            HStack(spacing: DesignTokens.Spacing.xs) {
                TextField("Search", text: self.$text, prompt: Text("Search").foregroundStyle(self.palette.textSecondary))
                    .foregroundStyle(self.palette.textPrimary)
                    .textFieldStyle(.roundedBorder)
                    .frame(minHeight: 44)
                    .accessibilityLabel(self.prompt)
                    .focused(self.$focused)
                    .submitLabel(.search)
                    .onSubmit { self.focused = false }
                if !self.text.isEmpty {
                    Button {
                        self.text = ""
                    } label: {
                        Label("Clear search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}

extension SearchFieldPlacement {
    /// Keep the search field visible after a push and pop in the same navigation stack.
    static var readingCatalog: Self {
        #if os(iOS)
            .navigationBarDrawer(displayMode: .always)
        #else
            .automatic
        #endif
    }
}
