//
//  QuoteSourceSheet.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import SwiftUI

struct QuoteSourceSheet: View {
    let source: String
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.dismiss) private var dismiss

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var theme

    private var palette: AppThemePalette { .themed(self.theme, for: self.colorScheme) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    if self.source.hasPrefix("RuneS:") {
                        Text(Self.title(for: self.source))
                            .font(DesignTokens.Typography.pageTitle)
                    }
                    Text(self.source)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(self.palette.textPrimary)
                        .textSelection(.enabled)
                    if let url = Self.webURL(in: self.source) {
                        Link(destination: url) {
                            Label("Open source", systemImage: "arrow.up.right")
                                .frame(minHeight: 44)
                                .foregroundStyle(self.palette.accent)
                        }
                        .accessibilityIdentifier("quote_source_link")
                    }
                    Text("This source identifies the original passage. Historical translation evidence is shown separately.")
                        .font(.footnote).foregroundStyle(self.palette.textSecondary)
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: .infinity)
            }
            .background(self.palette.background.ignoresSafeArea())
            .accessibilityIdentifier("quote_source_sheet")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .navigationTitle("Passage source")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { self.dismiss() }
                    }
                }
        }
        .tint(self.palette.accent)
        #if os(iOS)
            .presentationDetents(self.size.isAccessibilitySize ? [.large] : [.medium, .large])
        #endif
    }

    static func title(for source: String) -> String {
        let fields = source.split(separator: ";")
        guard source.hasPrefix("RuneS:"), fields.count > 1,
              let identifier = fields[1].split(separator: "/").first else { return "Passage source" }
        return "RuneS · " + identifier.trimmingCharacters(in: .whitespaces)
    }

    static func webURL(in source: String) -> URL? {
        for line in source.components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ";"))).reversed() {
            guard let url = URL(string: line.trimmingCharacters(in: .whitespacesAndNewlines)),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { continue }
            return url
        }
        return nil
    }
}
