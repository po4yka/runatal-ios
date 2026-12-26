//
//  QuoteReading.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation

protocol QuoteReading: Sendable {
    func quote(id: UUID) async throws -> QuoteRecord?
    func readingQuote(in collection: QuoteCollection, mode: WidgetMode, date: Date, avoiding currentID: UUID?) async throws -> QuoteRecord?
    func moveQuote(id: UUID, to collection: QuoteCollection) async throws -> QuoteRecord

    func hideQuote(id: UUID) async throws -> QuoteRecord
    func softDeleteQuote(id: UUID, deletedAt: Date) async throws -> QuoteRecord
}

protocol QuoteTranslationReading: Sendable {
    func latestTranslation(for quoteID: UUID, script: RunicScript) async throws -> TranslationResult?
}

extension QuoteProvider: QuoteReading {}
extension TranslationProvider: QuoteTranslationReading {}

protocol ReadingLibraryProviding: Sendable {
    func previewQuote(in collection: QuoteCollection, includesPersonal: Bool) async throws -> QuoteRecord?
}

protocol ReadingTranslationsProviding: Sendable {
    func latestTranslations(for quoteIDs: [UUID], script: RunicScript) async throws -> [UUID: TranslationResult]
}

extension QuoteProvider: ReadingLibraryProviding {}
extension TranslationProvider: ReadingTranslationsProviding {}
