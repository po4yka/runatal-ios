//
//  TranslationAccuracyContextView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct TranslationAccuracyContextView: View {
    var script: RunicScript = .elder

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("How to read the results")
                    .font(.system(.title, design: .serif).weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                self.paragraph("Transliterate", "Keep the original words and write them in runes. Letters that have no match can stay in the output.")
                self.paragraph("Translate", "Start with English. Runatal uses a collection of phrases, grammar rules and dictionaries saved on this device.")
                Divider()
                self.paragraph("Strict", "Each result needs a source. A source may cover individual words without confirming the grammar. The evidence can support a reconstruction even when no inscription records the whole phrase. If evidence is missing, the result is unavailable.")
                self.paragraph("Readable and Decorative", "These settings can use a paraphrase or keep the sound of a modern word. Check the evidence and notes for approximations.")
                Divider()
                self.paragraph("Evidence", "Attested means the form is recorded in a source. Reconstructed means the reading is inferred. Approximate results can include modern adaptations. Open Sources to check the references.")
                self.paragraph("Reading details", "The italic line gives a normalized spelling for dictionaries. The diplomatic spelling shows the form used to write the runes.")
                self.paragraph("Cirth", "Angerthas Erebor is a fictional writing system. Its sources describe how to write English in Cirth. Copied text needs a compatible font.")
                NavigationLink {
                    RuneReferenceView(initialScript: self.script)
                } label: {
                    HStack {
                        Text("Explore runes")
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .accessibilityHidden(true)
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(self.palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("translation_rune_reference_link")
            }
            .padding(DesignTokens.Spacing.lg)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("translation_accuracy_view")
        .foregroundStyle(self.palette.textPrimary)
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        .navigationTitle(String(localized: "translation.accuracy.title"))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private func paragraph(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(body)
                .font(.body)
                .foregroundStyle(self.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    NavigationStack {
        TranslationAccuracyContextView()
    }
}
