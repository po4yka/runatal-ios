//
//  QuoteQueries.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import SwiftData

/// Shared visibility and ordering keep limited daily/random reads aligned with full library reads.
enum QuoteQueries {
    static func descriptor() -> FetchDescriptor<Quote> {
        FetchDescriptor<Quote>(
            predicate: #Predicate { !$0.isSoftDeleted && !$0.isHidden && $0.catalogAlias == nil },
            sortBy: [SortDescriptor(\.createdAt)],
        )
    }

    static func descriptor(in collection: QuoteCollection, includesPersonal: Bool) -> FetchDescriptor<Quote> {
        let all = collection == .all
        let raw = collection.rawValue
        let fallback = QuoteCollection.motivation.rawValue
        var descriptor = self.descriptor()
        descriptor.predicate = #Predicate<Quote> {
            !$0.isHidden && !$0.isSoftDeleted && $0.catalogAlias == nil
                && (includesPersonal || (!$0.isUserGenerated && $0.builtInID != nil))
                && (all || ($0.collectionRaw ?? fallback) == raw)
        }
        return descriptor
    }

    static func libraryDescriptor(in collection: QuoteCollection = .all) -> FetchDescriptor<Quote> {
        var descriptor = self.descriptor(in: collection, includesPersonal: true)
        descriptor.propertiesToFetch = [\.id, \.textLatin, \.author, \.collectionRaw, \.isHidden, \.isSoftDeleted, \.catalogAlias, \.createdAt, \.isUserGenerated, \.builtInID]
        return descriptor
    }

    static func visible(in context: ModelContext) throws -> [Quote] {
        try context.fetch(self.descriptor())
    }

    static func count(in context: ModelContext) throws -> Int {
        try context.fetchCount(self.descriptor())
    }

    static func quote(at index: Int, in context: ModelContext) throws -> Quote {
        var descriptor = self.descriptor()
        descriptor.fetchLimit = 1
        descriptor.fetchOffset = index
        guard let quote = try context.fetch(descriptor).first else { throw QuoteRepositoryError.noQuotesAvailable }
        return quote
    }
}
