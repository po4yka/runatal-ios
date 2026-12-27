//
//  TranslationBackfillBatchTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Testing

@MainActor
@Suite(.serialized, .tags(.repository))
struct TranslationBackfillBatchTests {
    @Test
    func failedBatchPreservesCheckpointAndRetryDoesNotRewriteCompletedQuotes() async throws {
        let context = try TestSupport.makeModelContext()
        for _ in 0 ..< 65 {
            context.insert(Quote(textLatin: "The wolf hunts at night", author: "Audit", isUserGenerated: true))
        }
        try context.save()
        let failure = BackfillCommitFailure()
        let worker = TranslationBackfillWorker(
            modelContainer: context.container,
            translationService: HistoricalTranslationService(),
            commit: { try failure.commit($0) },
        )
        await #expect(throws: TestError.self) { try await worker.run() }
        let persisted = ModelContext(context.container)
        let state = try #require(persisted.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(state.processedCount == 32)
        #expect(!state.isCompleted)
        let firstRecords = try persisted.fetch(FetchDescriptor<TranslationRecord>())
        #expect(firstRecords.count == 64)
        let timestamps = Dictionary(uniqueKeysWithValues: firstRecords.map { ($0.cacheKey, $0.updatedAt) })
        try await SwiftDataTranslationRepository(modelContext: context).backfillAllQuotes()
        let resumed = ModelContext(context.container)
        let complete = try #require(resumed.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(complete.isCompleted)
        #expect(complete.processedCount == 65)
        let allRecords = try resumed.fetch(FetchDescriptor<TranslationRecord>())
        #expect(allRecords.count == 130)
        for record in allRecords {
            if let original = timestamps[record.cacheKey] {
                #expect(record.updatedAt == original)
            }
        }
    }

    @Test
    func editBeforeTheLastCommitRollsBackTheCheckpointAndRetriesWithNewText() async throws {
        let context = try TestSupport.makeModelContext()
        let quotes = SwiftDataQuoteRepository(modelContext: context)
        let original = try quotes.createQuote(textLatin: "wolf", author: "Reader", source: nil, collection: .stoic)
        let service = HistoricalTranslationService()
        let worker = TranslationBackfillWorker(modelContainer: context.container, translationService: service)
        let pending = ModelContext(context.container)
        pending.autosaveEnabled = false
        let result = service.translate(text: original.textLatin, script: .younger)
        try SwiftDataTranslationRepository.stage(results: [result], for: original.id, sourceText: original.textLatin, in: pending)
        let checkpoint = TranslationBackfillState(processedCount: 1)
        checkpoint.isCompleted = true
        pending.insert(checkpoint)
        _ = try quotes.updateQuote(id: original.id, textLatin: "king", author: "Reader", source: nil, collection: .stoic)

        let batch = try worker.commitBatch(in: pending, sources: [original.id: original.textLatin], isComplete: true)
        #expect(!batch.isComplete)
        #expect(!batch.didCommit)
        #expect(!pending.hasChanges)
        #expect(try context.fetchCount(FetchDescriptor<TranslationBackfillState>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<TranslationRecord>()) == 0)

        try await worker.run()
        let reader = ModelContext(context.container)
        let records = try reader.fetch(FetchDescriptor<TranslationRecord>())
        #expect(records.count == 2)
        #expect(records.allSatisfy { $0.quoteID == original.id && $0.sourceText == "king" })
        let state = try #require(reader.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(state.isCompleted)
        #expect(state.processedCount == 1)
    }

    @Test
    func exactBatchBoundaryFinishesOnceAndRelaunchSkipsTheCommit() async throws {
        let context = try TestSupport.makeModelContext()
        for _ in 0 ..< 4 { context.insert(Quote(textLatin: "The wolf hunts at night", author: "Audit")) }
        try context.save()
        let failure = BackfillCommitFailure()
        let worker = TranslationBackfillWorker(
            modelContainer: context.container,
            translationService: HistoricalTranslationService(),
            batchSize: 4,
            commit: { try failure.commit($0) },
        )
        try await worker.run()
        try await worker.run()
        let state = try #require(context.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(state.isCompleted)
        #expect(state.processedCount == 4)
        #expect(try context.fetchCount(FetchDescriptor<TranslationRecord>()) == 8)
    }

    @Test
    func cancellationStopsBeforeFurtherBatchesWithoutMarkingCompletion() async throws {
        let context = try TestSupport.makeModelContext()
        for _ in 0 ..< 65 {
            context.insert(Quote(textLatin: "The wolf hunts at night", author: "Audit"))
        }
        try context.save()
        let repository = SwiftDataTranslationRepository(modelContext: context)
        let task = Task { try await repository.backfillAllQuotes() }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        let persisted = ModelContext(context.container)
        let state = try persisted.fetch(FetchDescriptor<TranslationBackfillState>()).first
        #expect(state?.isCompleted != true)
        #expect((state?.processedCount ?? 0) <= 32)
    }
}

private final class BackfillCommitFailure: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    func commit(_ context: ModelContext) throws {
        let call = self.lock.withLock { self.calls += 1; return self.calls }
        if call == 2 {
            throw TestError(message: "Second batch failed")
        }
        try context.save()
    }
}
