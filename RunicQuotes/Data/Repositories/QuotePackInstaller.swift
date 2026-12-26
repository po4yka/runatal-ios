//
//  QuotePackInstaller.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import SwiftData

/// Imports content, durable quote identities and the installed flag in one owned transaction.
final class QuotePackInstaller: Sendable {
    private let container: ModelContainer
    private let commit: @Sendable (ModelContext) throws -> Void

    init(modelContext: ModelContext, commit: @escaping @Sendable (ModelContext) throws -> Void = { try $0.save() }) {
        self.container = modelContext.container
        self.commit = commit
    }

    @discardableResult
    func install(packID: String) throws -> Int {
        guard let pack = try QuotePack.loadCatalog().first(where: { $0.id == packID }) else {
            throw QuoteRepositoryError.invalidSeedData
        }
        let context = ModelContext(self.container)
        context.autosaveEnabled = false
        do {
            let preferences = try UserPreferences.getOrCreate(in: context)
            let added = try Self.stage(packs: [pack], in: context)
            preferences.installedPackIDs.insert(pack.id)
            try self.commit(context)
            NotificationCenter.default.post(name: .libraryDidChange, object: nil)
            NotificationCenter.default.post(name: .preferencesDidChange, object: nil)
            return added
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Also repairs legacy installed flags that previously imported no content.
    static func stageLegacyInstalls(preferences: [UserPreferences], in context: ModelContext) throws {
        let installed = preferences.reduce(into: Set<String>()) { $0.formUnion($1.installedPackIDs) }
        guard !installed.isEmpty else { return }
        let packs = try QuotePack.loadCatalog().filter { installed.contains($0.id) }
        _ = try Self.stage(packs: packs, in: context)
    }

    private static func linkLegacyImport(
        _ imported: QuoteSeedReceipt,
        to canonical: QuoteSeedReceipt,
        entry: QuoteCatalogEntry,
        seed: QuoteCatalogEntry,
        in context: ModelContext,
    ) throws {
        guard let oldID = imported.quoteID, oldID != canonical.quoteID,
              let old = try context.fetch(FetchDescriptor<Quote>(predicate: #Predicate { $0.id == oldID })).first,
              old.builtInID == imported.seedID, !old.isUserGenerated, !old.isHidden, !old.isSoftDeleted,
              old.textLatin == entry.textLatin, old.author == entry.author, old.source == entry.source,
              old.collection == entry.collection, old.storedTranslationMetadataData == nil,
              QuoteCatalogUpgrade.hasOnlyGeneratedGlyphs(old),
              let id = canonical.quoteID,
              let base = try context.fetch(FetchDescriptor<Quote>(predicate: #Predicate { $0.id == id })).first,
              base.builtInID == seed.id, base.textLatin == seed.textLatin, base.author == seed.author else { return }
        old.catalogAlias = id
        imported.quoteID = id
        for preferences in try context.fetch(FetchDescriptor<UserPreferences>()) where preferences.savedQuoteIDs.contains(oldID) {
            preferences.savedQuoteIDs.remove(oldID)
            preferences.savedQuoteIDs.insert(id)
        }
    }

    private static func stage(packs: [QuotePack], in context: ModelContext) throws -> Int {
        let receipts = try Dictionary(uniqueKeysWithValues: context.fetch(FetchDescriptor<QuoteSeedReceipt>()).map { ($0.seedID, $0) })
        let catalog = try QuoteSeedCatalog.load()
        var added = 0
        for pack in packs {
            for entry in pack.quotes {
                let identity = "pack:\(pack.id):\(entry.id)"
                // Compare only the two bundled catalogs. Never match a reader's own text.
                let seed = catalog.first { $0.textLatin == entry.textLatin && $0.author == entry.author }
                if let seed, let canonical = receipts[seed.id] {
                    if let imported = receipts[identity] {
                        try self.linkLegacyImport(imported, to: canonical, entry: entry, seed: seed, in: context)
                    } else {
                        context.insert(QuoteSeedReceipt(seedID: identity, quoteID: canonical.quoteID))
                    }
                    continue
                }
                guard receipts[identity] == nil else { continue }
                let quote = Quote(textLatin: entry.textLatin, author: entry.author, collection: entry.collection)
                quote.id = QuoteSeedReceipt.stableQuoteID(for: identity)
                quote.builtInID = identity
                quote.source = entry.source
                quote.runicElder = RunicTransliterator.transliterate(entry.textLatin, to: .elder).glyphOutput
                quote.runicYounger = RunicTransliterator.transliterate(entry.textLatin, to: .younger).glyphOutput
                quote.runicCirth = RunicTransliterator.transliterate(entry.textLatin, to: .cirth).glyphOutput
                context.insert(quote)
                context.insert(QuoteSeedReceipt(seedID: identity, quoteID: quote.id))
                added += 1
            }
        }
        return added
    }
}
