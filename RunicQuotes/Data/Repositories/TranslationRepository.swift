//
//  TranslationRepository.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import os
import SwiftData

protocol TranslationRepository: Sendable {
    func latestTranslation(for quoteID: UUID, script: RunicScript) throws -> TranslationResult?
    func latestTranslations(for quoteIDs: [UUID], script: RunicScript) throws -> [UUID: TranslationResult]
    func cache(result: TranslationResult, for quoteID: UUID, sourceText: String) throws
    func cache(results: [TranslationResult], for quoteID: UUID, sourceText: String) throws
    func deleteTranslations(for quoteID: UUID) throws
    func backfillAllQuotes() async throws
}

final class SwiftDataTranslationRepository: TranslationRepository {
    private static let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "TranslationCache")
    private let modelContainer: ModelContainer
    private let translationService: HistoricalTranslationService
    private let persistsRepairs: Bool

    init(
        modelContext: ModelContext,
        translationService: HistoricalTranslationService = HistoricalTranslationService(),
        persistsRepairs: Bool = true,
    ) {
        self.modelContainer = modelContext.container
        self.translationService = translationService
        self.persistsRepairs = persistsRepairs
    }

    private func makeContext() -> ModelContext {
        let context = ModelContext(self.modelContainer)
        context.autosaveEnabled = false
        return context
    }

    func latestTranslation(for quoteID: UUID, script: RunicScript) throws -> TranslationResult? {
        try self.latestTranslations(for: [quoteID], script: script)[quoteID]
    }

    func latestTranslations(for quoteIDs: [UUID], script: RunicScript) throws -> [UUID: TranslationResult] {
        guard !quoteIDs.isEmpty else { return [:] }
        let context = self.makeContext()
        let quotes = try context.fetch(FetchDescriptor<Quote>(predicate: #Predicate { quoteIDs.contains($0.id) && !$0.isSoftDeleted }))
        guard !quotes.isEmpty else { return [:] }
        let byID = Dictionary(uniqueKeysWithValues: quotes.map { ($0.id, $0) })
        let scriptRaw = script.rawValue
        let engineVersion = self.translationService.engineVersion(for: script)
        let datasetVersion = self.translationService.datasetVersion
        let records = try context.fetch(FetchDescriptor<TranslationRecord>(predicate: #Predicate {
            quoteIDs.contains($0.quoteID) && $0.scriptRaw == scriptRaw && $0.engineVersion == engineVersion && $0.datasetVersion == datasetVersion
        }, sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
        var results: [UUID: TranslationResult] = [:]
        var repairedSources: [UUID: String] = [:]
        for record in records {
            guard results[record.quoteID] == nil, repairedSources[record.quoteID] == nil,
                  let quote = byID[record.quoteID], record.sourceText == quote.textLatin else { continue }
            do {
                results[record.quoteID] = try record.decodedResult()
            } catch is DecodingError {
                results[record.quoteID] = try self.recoverInvalidRecord(record, for: quote, in: context)
                repairedSources[record.quoteID] = quote.textLatin
            } catch is TranslationRecordError {
                results[record.quoteID] = try self.recoverInvalidRecord(record, for: quote, in: context)
                repairedSources[record.quoteID] = quote.textLatin
            }
        }
        return try Self.finalizeLookup(results, repairedSources: repairedSources, in: context)
    }

    /// A rejected repair cannot be returned to the reader, even as a transient result.
    static func finalizeLookup(
        _ results: [UUID: TranslationResult],
        repairedSources: [UUID: String],
        in context: ModelContext,
    ) throws -> [UUID: TranslationResult] {
        if context.hasChanges {
            guard try self.commitIfCurrent(context, sources: repairedSources) else {
                return results.filter { repairedSources[$0.key] == nil }
            }
            let info: [AnyHashable: Any]? = repairedSources.count == 1 ? ["quoteID": repairedSources.keys.first as Any] : nil
            NotificationCenter.default.post(name: .translationCacheUpdated, object: nil, userInfo: info)
        }
        return results
    }

    private func recoverInvalidRecord(_ record: TranslationRecord, for quote: Quote, in context: ModelContext) throws -> TranslationResult? {
        Self.logger.error("Discarding malformed derived translation cache record")
        let script = record.script
        let fidelity = record.fidelity
        let variant = record.requestedVariant ?? .longBranch
        let result = self.translationService.translate(text: quote.textLatin, script: script, fidelity: fidelity, youngerVariant: variant)
        // The widget can recover a display value but must not write to the app's cache after an erase.
        if self.persistsRepairs {
            context.delete(record)
            quote.translationBackfillSignature = nil
            quote.translationBackfillSourceText = nil
            try Self.stage(results: [result], for: quote, in: context)
        }
        return result.isAvailable ? result : nil
    }

    func cache(result: TranslationResult, for quoteID: UUID, sourceText: String) throws {
        try self.cache(results: [result], for: quoteID, sourceText: sourceText)
    }

    func cache(results: [TranslationResult], for quoteID: UUID, sourceText: String) throws {
        guard !results.isEmpty else { return }
        try SwiftDataQuoteRepository.writeLock.withLock {
            let context = self.makeContext()
            try Self.stage(results: results, for: quoteID, sourceText: sourceText, in: context)
            try context.save()
        }
        NotificationCenter.default.post(name: .translationCacheUpdated, object: nil, userInfo: ["quoteID": quoteID])
    }

    /// Translation runs outside the write lock. Recheck the source in a fresh context before
    /// committing so that a concurrent edit or permanent erase also removes every cached copy.
    static func commitIfCurrent(
        _ context: ModelContext,
        sources: [UUID: String],
        commit: (ModelContext) throws -> Void = { try $0.save() },
    ) throws -> Bool {
        try SwiftDataQuoteRepository.writeLock.withLock {
            let ids = Array(sources.keys)
            if !ids.isEmpty {
                var descriptor = FetchDescriptor<Quote>(predicate: #Predicate { ids.contains($0.id) && !$0.isSoftDeleted })
                descriptor.propertiesToFetch = [\.id, \.textLatin]
                let reader = ModelContext(context.container)
                let current = try reader.fetch(descriptor)
                guard current.count == ids.count, current.allSatisfy({ sources[$0.id] == $0.textLatin }) else {
                    context.rollback()
                    return false
                }
            }
            try commit(context)
            return true
        }
    }

    static func stage(results: [TranslationResult], for quoteID: UUID, sourceText: String, in context: ModelContext) throws {
        guard !results.isEmpty else { return }
        var quoteDescriptor = FetchDescriptor<Quote>(predicate: #Predicate { $0.id == quoteID })
        quoteDescriptor.fetchLimit = 1
        guard let quote = try context.fetch(quoteDescriptor).first else { throw QuoteRepositoryError.quoteNotFound }
        guard quote.textLatin == sourceText else { throw TranslationCacheError.sourceChanged }
        try self.stage(results: results, for: quote, in: context)
    }

    /// The caller already owns this quote in the transaction. Fetch all matching records once.
    static func stage(results: [TranslationResult], for quote: Quote, in context: ModelContext) throws {
        guard !results.isEmpty else { return }
        guard quote.modelContext === context else { throw QuoteRepositoryError.quoteNotFound }
        let quoteID = quote.id
        let sourceText = quote.textLatin
        let keys = try results.map { result in
            guard result.sourceText == sourceText else { throw TranslationCacheError.sourceChanged }
            guard result.confidence.isFinite else { throw TranslationRecordError.invalidMetadata }
            return TranslationRecord.makeCacheKey(
                quoteID: quoteID,
                script: result.script,
                fidelity: result.fidelity,
                requestedVariant: result.requestedVariant,
                engineVersion: result.engineVersion,
                datasetVersion: result.datasetVersion,
            )
        }
        let descriptor = FetchDescriptor<TranslationRecord>(predicate: #Predicate { keys.contains($0.cacheKey) })
        var records = try Dictionary(uniqueKeysWithValues: context.fetch(descriptor).map { ($0.cacheKey, $0) })
        for (key, result) in zip(keys, results) {
            if let existing = records[key] {
                try self.update(existing, with: result)
            } else {
                let record = try TranslationRecord(result: result, quoteID: quoteID)
                record.updatedAt = Date()
                context.insert(record)
                records[key] = record
            }
        }
    }

    private static func update(_ existing: TranslationRecord, with result: TranslationResult) throws {
        let encoder = JSONEncoder()
        existing.sourceText = result.sourceText
        existing.derivationKindRaw = result.derivationKind.rawValue
        existing.historicalStageRaw = result.historicalStage.rawValue
        existing.createdAt = result.createdAt
        existing.normalizedForm = result.normalizedForm
        existing.diplomaticForm = result.diplomaticForm
        existing.glyphOutput = result.glyphOutput
        existing.resolutionStatusRaw = result.resolutionStatus.rawValue
        existing.supportLevelRaw = result.supportLevel.rawValue
        existing.evidenceTierRaw = result.evidenceTier.rawValue
        existing.confidence = result.confidence
        existing.notesData = try encoder.encode(result.notes)
        existing.unresolvedTokensData = try encoder.encode(result.unresolvedTokens)
        existing.provenanceData = try encoder.encode(result.provenance)
        existing.tokenBreakdownData = try encoder.encode(result.tokenBreakdown)
        existing.attestationRefsData = try encoder.encode(result.attestationRefs)
        existing.inputLanguageRaw = result.inputLanguage.rawValue
        existing.userFacingWarningsData = try encoder.encode(result.userFacingWarnings)
        existing.updatedAt = Date()
    }

    func deleteTranslations(for quoteID: UUID) throws {
        let context = self.makeContext()
        try Self.stageDeletion(for: quoteID, in: context)
        try context.save()
        NotificationCenter.default.post(name: .translationCacheUpdated, object: nil, userInfo: ["quoteID": quoteID])
    }

    /// Remove cache entries left by older builds after an edit or permanent erase.
    /// Read only the source fields in bounded batches, before the catalog migration starts.
    static func removeObsoleteSources(in context: ModelContext) throws {
        let size = 128
        var descriptor = FetchDescriptor<TranslationRecord>()
        descriptor.propertiesToFetch = [\.quoteID, \.sourceText]
        descriptor.includePendingChanges = false
        let records = try context.fetch(descriptor, batchSize: size)
        for start in stride(from: records.startIndex, to: records.endIndex, by: size) {
            let batch = records[start ..< min(start + size, records.endIndex)]
            let ids = batch.map(\.quoteID)
            var quotes = FetchDescriptor<Quote>(predicate: #Predicate { ids.contains($0.id) })
            quotes.propertiesToFetch = [\.id, \.textLatin]
            let sources = try Dictionary(uniqueKeysWithValues: context.fetch(quotes).map { ($0.id, $0.textLatin) })
            for record in batch where sources[record.quoteID] != record.sourceText {
                context.delete(record)
            }
        }
    }

    static func stageDeletion(for quoteID: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<TranslationRecord>(predicate: #Predicate { $0.quoteID == quoteID })
        for record in try context.fetch(descriptor) {
            context.delete(record)
        }
    }

    func backfillAllQuotes() async throws {
        try await TranslationBackfillWorker(modelContainer: self.modelContainer, translationService: self.translationService).run()
    }

}

enum TranslationCacheError: Error {
    case sourceChanged
}
