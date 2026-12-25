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
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.prompt)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            HStack(spacing: DesignTokens.Spacing.xs) {
                TextField("Search", text: self.$text)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(self.prompt)
                    .focused(self.$focused)
                    .submitLabel(.search)
                    .onSubmit { self.focused = false }
                if !self.text.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") {
                        self.text = ""
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .frame(minWidth: 44, minHeight: 44)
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
