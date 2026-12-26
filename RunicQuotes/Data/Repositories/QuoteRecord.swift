//
//  QuoteRecord.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation

/// Sendable snapshot of a Quote model used across actor boundaries.
struct QuoteRecord: Identifiable, Equatable {
    let builtInID: String?
    let deletionID: UUID?
    let savedScript: RunicScript?
    let savedAsTransliteration: Bool
    let id: UUID
    let textLatin: String
    let author: String
    let source: String?
    let collection: QuoteCollection
    let runicElder: String?
    let runicYounger: String?
    let runicCirth: String?
    let cirthEncodingRaw: String?
    let storedTranslationMetadataData: Data?
    let createdAt: Date
    let isHidden: Bool
    let isDeleted: Bool
    let deletedAt: Date?
    let isUserGenerated: Bool
    let isPersonal: Bool

    init(from quote: Quote) {
        self.id = quote.id
        self.builtInID = quote.builtInID
        self.deletionID = quote.deletionID
        self.savedScript = quote.savedScriptRaw.flatMap(RunicScript.init(rawValue:))
        self.savedAsTransliteration = quote.savedAsTransliteration == true
        self.textLatin = quote.textLatin
        self.author = quote.author
        self.source = quote.source
        self.collection = quote.collection
        self.runicElder = quote.runicElder
        self.runicYounger = quote.runicYounger
        self.runicCirth = quote.runicCirth
        self.cirthEncodingRaw = quote.cirthEncodingRaw
        self.storedTranslationMetadataData = quote.storedTranslationMetadataData
        self.createdAt = quote.createdAt
        self.isHidden = quote.isHidden
        self.isDeleted = quote.isSoftDeleted
        self.deletedAt = quote.deletedAt
        self.isUserGenerated = quote.isUserGenerated
        self.isPersonal = quote.isPersonal
    }

    func runicText(for script: RunicScript) -> String? {
        switch script {
        case .elder:
            self.runicElder
        case .younger:
            self.runicYounger
        case .cirth:
            self.runicCirth
        }
    }
}

/// Merge independent changes while rejecting two different edits to the same field.
struct QuoteEdit {
    let text: String
    let author: String
    let source: String?
    let collection: QuoteCollection

    func merging(original: QuoteRecord?, current: Quote) throws -> Self {
        guard let original else { return self }
        guard original.id == current.id else { throw QuoteRepositoryError.conflictingEdit }
        func value<T: Equatable>(_ before: T, _ draft: T, _ persisted: T) throws -> T {
            if before == draft { return persisted }
            guard before == persisted || draft == persisted else { throw QuoteRepositoryError.conflictingEdit }
            return draft
        }
        return try Self(
            text: value(original.textLatin, self.text, current.textLatin),
            author: value(original.author, self.author, current.author),
            source: value(original.source, self.source, current.source),
            collection: value(original.collection, self.collection, current.collection),
        )
    }
}

/// Lists need only the visible row. Fetch the complete reading after navigation.
struct LibraryQuote: Identifiable, Equatable, Sendable {
    let id: UUID
    let textLatin: String
    let author: String
    let collection: QuoteCollection
    let isPersonal: Bool
}

extension LibraryQuote {
    init?(from quote: Quote) {
        guard !quote.isHidden, !quote.isSoftDeleted, quote.catalogAlias == nil else { return nil }
        self.id = quote.id
        self.textLatin = quote.textLatin
        self.author = quote.author
        self.collection = quote.collection
        self.isPersonal = quote.isPersonal
    }
}
