//
//  TranslationBackfillWorker.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import SwiftData

/// Rebuilds derived data in bounded, resumable transactions without holding model instances across yields.
struct TranslationBackfillWorker {
    typealias Commit = @Sendable (ModelContext) throws -> Void

    let modelContainer: ModelContainer
    let translationService: HistoricalTranslationService
    var batchSize = 32
    var commit: Commit = { try $0.save() }

    func run() async throws {
        guard self.batchSize > 0 else { throw TranslationBackfillError.invalidBatchSize }
        try Task.checkCancellation()
        let version = self.translationService.versionSignature
        let dataset = self.translationService.datasetVersion
        let signature = "\(version)|\(dataset)"
        var didCommit = false
        defer {
            // One invalidation also covers a partial run interrupted after a durable batch.
            if didCommit { NotificationCenter.default.post(name: .translationCacheUpdated, object: nil) }
        }
        while true {
            try Task.checkCancellation()
            let batch = try self.processBatch(version: version, dataset: dataset, signature: signature)
            didCommit = didCommit || batch.didCommit
            if batch.isComplete { return }
            await Task.yield()
        }
    }

    private func processBatch(version: String, dataset: String, signature: String) throws -> (isComplete: Bool, didCommit: Bool) {
        let context = ModelContext(self.modelContainer)
        context.autosaveEnabled = false
        do {
            var pending = self.pendingDescriptor(signature: signature)
            pending.fetchLimit = self.batchSize == Int.max ? Int.max : self.batchSize + 1
            let pendingQuotes = try context.fetch(pending)
            let quotes = pendingQuotes.prefix(self.batchSize)
            let state = try self.state(in: context)
            if quotes.isEmpty && state.isCompleted && state.engineVersion == version && state.datasetVersion == dataset {
                return (true, false)
            }
            let completedCount = try context.fetchCount(self.completedDescriptor(signature: signature))
            state.engineVersion = version
            state.datasetVersion = dataset
            if state.startedAt == nil || state.isCompleted {
                state.startedAt = Date()
            }
            let sources = Dictionary(uniqueKeysWithValues: quotes.map { ($0.id, $0.textLatin) })
            for quote in quotes {
                let elder = self.translationService.translate(text: quote.textLatin, script: .elder, fidelity: .strict)
                let younger = self.translationService.translate(text: quote.textLatin, script: .younger, fidelity: .strict, youngerVariant: .longBranch)
                try SwiftDataTranslationRepository.stage(results: [elder, younger], for: quote, in: context)
                quote.translationBackfillSignature = signature
                quote.translationBackfillSourceText = quote.textLatin
            }
            state.processedCount = completedCount + quotes.count
            state.updatedAt = Date()
            state.isCompleted = pendingQuotes.count <= self.batchSize
            state.completedAt = state.isCompleted ? Date() : nil
            return try self.commitBatch(in: context, sources: sources, isComplete: state.isCompleted)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// On a concurrent edit, discard both the results and the checkpoint. Fetch a fresh batch.
    func commitBatch(in context: ModelContext, sources: [UUID: String], isComplete: Bool) throws -> (isComplete: Bool, didCommit: Bool) {
        guard try SwiftDataTranslationRepository.commitIfCurrent(context, sources: sources, commit: self.commit) else {
            return (false, false)
        }
        return (isComplete, true)
    }

    private func pendingDescriptor(signature: String) -> FetchDescriptor<Quote> {
        FetchDescriptor<Quote>(
            predicate: #Predicate {
                !$0.isSoftDeleted && (($0.translationBackfillSignature ?? "") != signature || ($0.translationBackfillSourceText ?? "") != $0.textLatin)
            },
            sortBy: [SortDescriptor(\.createdAt)],
        )
    }

    private func completedDescriptor(signature: String) -> FetchDescriptor<Quote> {
        FetchDescriptor<Quote>(predicate: #Predicate {
            !$0.isSoftDeleted && ($0.translationBackfillSignature ?? "") == signature && ($0.translationBackfillSourceText ?? "") == $0.textLatin
        })
    }

    private func state(in context: ModelContext) throws -> TranslationBackfillState {
        var descriptor = FetchDescriptor<TranslationBackfillState>(predicate: #Predicate { $0.key == "translation-backfill-state" })
        descriptor.fetchLimit = 1
        if let state = try context.fetch(descriptor).first {
            return state
        }
        let state = TranslationBackfillState()
        context.insert(state)
        return state
    }
}

enum TranslationBackfillError: Error {
    case invalidBatchSize
}
