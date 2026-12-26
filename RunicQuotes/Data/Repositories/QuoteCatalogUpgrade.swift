//
//  QuoteCatalogUpgrade.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import SwiftData

/// Corrects unchanged catalog content while preserving exact saved runes and user edits.
enum QuoteCatalogUpgrade {
    /// The frozen legacy catalog had no sources. Current personal and pack rows
    /// only need inspection when they still carry a retired rune encoding.
    static func candidates(includeUnidentified: Bool) -> FetchDescriptor<Quote> {
        if includeUnidentified { return FetchDescriptor<Quote>() }
        let retired = "ANGERTHAS_LATIN_V1"
        let needsUpgrade = #Predicate<Quote> {
            ($0.runicTransliterationVersion ?? 0) < 3 || ($0.cirthEncodingRaw ?? retired) == retired
                || ($0.builtInID != nil && $0.source == nil)
        }
        return FetchDescriptor(predicate: needsUpgrade)
    }

    static func stage(entries: [QuoteCatalogEntry], quotes: [Quote], in context: ModelContext) throws {
        guard !quotes.isEmpty else { return }
        let legacy = try Dictionary(uniqueKeysWithValues: QuoteSeedCatalog.legacyIdentities().map { ($0.id, $0) })
        let current = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        for quote in quotes {
            guard let id = quote.builtInID, let original = legacy[id], let replacement = current[id],
                  !quote.isUserGenerated, quote.textLatin == original.textLatin, quote.author == original.author,
                  quote.source == original.source else { continue }
            if quote.textLatin != replacement.textLatin, quote.storedTranslationMetadataData != nil || !self.hasOnlyGeneratedGlyphs(quote) {
                quote.source = "Legacy catalog wording retained with saved runic content; original attribution is not revalidated. Current catalog reference (not an exact quotation match):\n\(replacement.source ?? "Source unavailable")"
                continue
            }
            if quote.textLatin != replacement.textLatin {
                quote.textLatin = replacement.textLatin
                quote.runicElder = RunicTransliterator.transliterate(replacement.textLatin, to: .elder).glyphOutput
                quote.runicYounger = RunicTransliterator.transliterate(replacement.textLatin, to: .younger).glyphOutput
                quote.runicCirth = RunicTransliterator.transliterate(replacement.textLatin, to: .cirth).glyphOutput
                quote.translationBackfillSignature = nil
                quote.translationBackfillSourceText = nil
                try SwiftDataTranslationRepository.stageDeletion(for: quote.id, in: context)
            }
            quote.author = replacement.author
            quote.source = replacement.source
            // Preserve the user's shelf, visibility, archive status, UUID and bookmarks.
        }
    }

    static func hasOnlyGeneratedGlyphs(_ quote: Quote) -> Bool {
        RunicScript.allCases.allSatisfy { script in
            guard let stored = quote.runicText(for: script) else { return true }
            return stored == RunicTransliterator.transliterate(quote.textLatin, to: script).glyphOutput
        }
    }
}
