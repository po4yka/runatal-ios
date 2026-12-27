//
//  DatabaseCoordinatorTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import SwiftData
import Synchronization
import Testing

@Suite(.serialized, .tags(.actors))
struct DatabaseCoordinatorTests {
    @Test
    func seedIfNeededCoalescesConcurrentRequests() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy(seedDelay: 0.05)
        let translationRepository = DatabaseTranslationRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { _, _ in
                quoteRepository.recordFactoryUse()
                return quoteRepository
            },
            translationRepositoryFactory: { _, _ in translationRepository },
        )

        async let firstSeed: Void = coordinator.seedIfNeeded()
        async let secondSeed: Void = coordinator.seedIfNeeded()
        _ = try await (firstSeed, secondSeed)

        #expect(quoteRepository.seedCallCount == 1)
        #expect(quoteRepository.factoryUseCount == 1)
    }

    @Test
    func seedIfNeededSkipsWorkAfterSuccessfulCompletion() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { _, _ in
                quoteRepository.recordFactoryUse()
                return quoteRepository
            },
        )

        try await coordinator.seedIfNeeded()
        try await coordinator.seedIfNeeded()

        #expect(quoteRepository.seedCallCount == 1)
        #expect(quoteRepository.factoryUseCount == 1)
    }

    @Test
    func seedIfNeededRetriesFailureThenRemembersSuccess() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy(seedFailures: 1)
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { context, _ in
                quoteRepository.recordFactoryUse(in: context)
                return quoteRepository
            },
        )

        await #expect(throws: DatabaseSeedError.failed) {
            try await coordinator.seedIfNeeded()
        }
        try await coordinator.seedIfNeeded()
        try await coordinator.seedIfNeeded()

        #expect(quoteRepository.seedCallCount == 2)
        #expect(quoteRepository.factoryUseCount == 2)
        #expect(quoteRepository.quoteCountAtSuccessfulSeed == 0)
    }

    @Test
    func purgeExpiredQuotesUsesInjectedRepository() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy()
        let translationRepository = DatabaseTranslationRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { _, _ in
                quoteRepository.recordFactoryUse()
                return quoteRepository
            },
            translationRepositoryFactory: { _, _ in translationRepository },
        )

        try await coordinator.purgeExpiredQuotes()

        #expect(quoteRepository.purgeCallCount == 1)
        #expect(quoteRepository.lastCutoffDate != nil)
    }

    @Test
    func backfillTranslationsUsesInjectedRepository() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy()
        let translationRepository = DatabaseTranslationRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { _, _ in quoteRepository },
            translationRepositoryFactory: { _, _ in translationRepository },
        )

        await coordinator.backfillTranslations()

        #expect(translationRepository.backfillCallCount == 1)
    }

    @Test
    func purgeFailureDiscardsPendingChangesBeforeBackfill() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy(purgeFails: true)
        let translationRepository = DatabaseTranslationRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { context, _ in
                quoteRepository.recordFactoryUse(in: context)
                return quoteRepository
            },
            translationRepositoryFactory: { context, _ in
                translationRepository.use(context)
                return translationRepository
            },
        )

        await #expect(throws: (any Error).self) { try await coordinator.purgeExpiredQuotes() }
        await coordinator.backfillTranslations()

        #expect(quoteRepository.purgeCallCount == 1)
        #expect(translationRepository.backfillCallCount == 1)
        #expect(translationRepository.quoteCountAtBackfill == 0)
    }

    @Test
    @MainActor
    func backfillFailurePreservesSavedProgressAndDiscardsPendingChanges() async throws {
        let container = try makeContainer()
        let quoteRepository = DatabaseQuoteRepositorySpy()
        let translationRepository = DatabaseTranslationRepositorySpy(backfillFails: true)
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { context, _ in
                quoteRepository.recordFactoryUse(in: context)
                return quoteRepository
            },
            translationRepositoryFactory: { context, _ in
                translationRepository.use(context)
                return translationRepository
            },
        )

        await coordinator.backfillTranslations()
        try await coordinator.purgeExpiredQuotes()

        #expect(translationRepository.backfillCallCount == 1)
        #expect(quoteRepository.quoteCountAtSuccessfulPurge == 0)
        let context = ModelContext(container)
        let savedProgress = try #require(context.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(savedProgress.processedCount == 1)
    }

    @Test
    func maintenanceOperationsShareActorOwnedContext() async throws {
        let container = try makeContainer()
        let contexts = DatabaseContextProbe()
        let quoteRepository = DatabaseQuoteRepositorySpy()
        let translationRepository = DatabaseTranslationRepositorySpy()
        let coordinator = DatabaseCoordinator(
            modelContainer: container,
            quoteRepositoryFactory: { context, _ in
                contexts.record(context)
                return quoteRepository
            },
            translationRepositoryFactory: { context, _ in
                contexts.record(context)
                return translationRepository
            },
        )

        try await coordinator.seedIfNeeded()
        try await coordinator.purgeExpiredQuotes()
        await coordinator.backfillTranslations()

        #expect(contexts.identifiers.count == 3)
        #expect(Set(contexts.identifiers).count == 1)
        #expect(quoteRepository.seedCallCount == 1)
        #expect(quoteRepository.purgeCallCount == 1)
        #expect(translationRepository.backfillCallCount == 1)
    }

    @Test
    @MainActor
    func maintenancePersistsSeedAndCompletedTranslationBackfill() async throws {
        let container = try makeContainer()
        let coordinator = DatabaseCoordinator(modelContainer: container)

        try await coordinator.seedIfNeeded()
        await coordinator.backfillTranslations()

        let context = ModelContext(container)
        let quotes = try context.fetch(FetchDescriptor<Quote>())
        let state = try #require(context.fetch(FetchDescriptor<TranslationBackfillState>()).first)
        #expect(!quotes.isEmpty)
        #expect(state.isCompleted)
        #expect(state.processedCount == quotes.count)
        #expect(state.completedAt != nil)
    }

    private func makeContainer() throws -> ModelContainer {
        try TestSupport.makeModelContainer()
    }
}

private final class DatabaseContextProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedIdentifiers: [ObjectIdentifier] = []
    /// Retain contexts to prevent address reuse; the probe never performs storage operations.
    private var retainedContexts: [ModelContext] = []

    var identifiers: [ObjectIdentifier] {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.recordedIdentifiers
    }

    func record(_ context: ModelContext) {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.retainedContexts.append(context)
        self.recordedIdentifiers.append(ObjectIdentifier(context))
    }
}

private final class DatabaseQuoteRepositorySpy: DatabaseQuoteRepository, @unchecked Sendable {
    private let lock = NSLock()
    private let seedDelay: TimeInterval
    private let purgeFails: Bool
    private var remainingSeedFailures: Int
    private var ownedContext: ModelContext?

    private(set) var seedCallCount = 0
    private(set) var purgeCallCount = 0
    private(set) var factoryUseCount = 0
    private(set) var lastCutoffDate: Date?
    private(set) var quoteCountAtSuccessfulSeed: Int?
    private(set) var quoteCountAtSuccessfulPurge: Int?

    init(seedDelay: TimeInterval = 0, seedFailures: Int = 0, purgeFails: Bool = false) {
        self.seedDelay = seedDelay
        self.remainingSeedFailures = seedFailures
        self.purgeFails = purgeFails
    }

    func recordFactoryUse(in context: ModelContext? = nil) {
        self.lock.lock()
        self.factoryUseCount += 1
        self.ownedContext = context
        self.lock.unlock()
    }

    func allowSeeding() {
        self.lock.withLock { self.remainingSeedFailures = 0 }
    }

    func seedIfNeeded() throws {
        self.lock.lock()
        self.seedCallCount += 1
        let shouldFail = self.remainingSeedFailures > 0
        if shouldFail {
            self.remainingSeedFailures -= 1
        }
        let context = self.ownedContext
        self.lock.unlock()

        if shouldFail {
            context?.insert(Quote(textLatin: "Uncommitted failed seed", author: "Runatal", collection: .motivation))
            throw DatabaseSeedError.failed
        }
        if let context {
            let count = try context.fetchCount(FetchDescriptor<Quote>())
            self.lock.lock()
            self.quoteCountAtSuccessfulSeed = count
            self.lock.unlock()
        }
        if self.seedDelay > 0 {
            Thread.sleep(forTimeInterval: self.seedDelay)
        }
    }

    func purgeDeletedQuotes(before cutoffDate: Date) throws -> Int {
        self.lock.lock()
        self.purgeCallCount += 1
        self.lastCutoffDate = cutoffDate
        let context = self.ownedContext
        self.lock.unlock()
        if self.purgeFails {
            context?.insert(Quote(textLatin: "Uncommitted failed purge", author: "Runatal", collection: .motivation))
            throw DatabaseMaintenanceError.failed
        }
        if let context {
            let count = try context.fetchCount(FetchDescriptor<Quote>())
            self.lock.lock()
            self.quoteCountAtSuccessfulPurge = count
            self.lock.unlock()
        }
        return 2
    }
}

private enum DatabaseSeedError: Error {
    case failed
}

private enum DatabaseMaintenanceError: Error {
    case failed
}

private final class DatabaseTranslationRepositorySpy: DatabaseTranslationRepository, @unchecked Sendable {
    private let lock = NSLock()
    private let backfillFails: Bool
    private var ownedContext: ModelContext?
    private(set) var backfillCallCount = 0
    private(set) var quoteCountAtBackfill: Int?

    init(backfillFails: Bool = false) {
        self.backfillFails = backfillFails
    }

    func use(_ context: ModelContext) {
        self.lock.lock()
        self.ownedContext = context
        self.lock.unlock()
    }

    func backfillAllQuotes() async throws {
        let context = self.lock.withLock {
            self.backfillCallCount += 1
            return self.ownedContext
        }
        guard let context else { return }
        let count = try context.fetchCount(FetchDescriptor<Quote>())
        self.lock.withLock { self.quoteCountAtBackfill = count }
        if self.backfillFails {
            context.insert(TranslationBackfillState(processedCount: 1))
            try context.save()
            context.insert(Quote(textLatin: "Uncommitted failed backfill", author: "Runatal", collection: .motivation))
            throw DatabaseMaintenanceError.failed
        }
    }
}

extension DatabaseCoordinatorTests {
    @Test(arguments: [true, false])
    func overlappingSeedRequestsShareTheResultAndOnlyFailuresRetry(firstFails: Bool) async throws {
        let (gate, release) = AsyncStream<Void>.makeStream()
        let repository = SuspendedSeed(gate: gate, firstFails: firstFails)
        let coordinator = try DatabaseCoordinator(
            modelContainer: self.makeContainer(),
            quoteRepositoryFactory: { _, _ in repository },
        )
        let (first, second) = await coordinator.startSeedPair()
        release.finish()
        if firstFails {
            await #expect(throws: DatabaseSeedError.failed) { try await first.value }
            await #expect(throws: DatabaseSeedError.failed) { try await second.value }
        } else {
            try await first.value
            try await second.value
        }
        #expect(repository.seedCallCount == 1)
        try await coordinator.seedIfNeeded()
        #expect(repository.seedCallCount == (firstFails ? 2 : 1))
    }

    @Test
    func concurrentSeedFailuresRollBackBeforeTheNextSuccessfulRequest() async throws {
        let repository = DatabaseQuoteRepositorySpy(seedFailures: 2)
        let coordinator = try DatabaseCoordinator(
            modelContainer: self.makeContainer(),
            quoteRepositoryFactory: { context, _ in
                repository.recordFactoryUse(in: context)
                return repository
            },
        )
        let first = Task { try await coordinator.seedIfNeeded() }
        let second = Task { try await coordinator.seedIfNeeded() }
        await #expect(throws: DatabaseSeedError.failed) { try await first.value }
        await #expect(throws: DatabaseSeedError.failed) { try await second.value }

        // Synchronous seed work can finish before the other caller enters the actor.
        let attempts = repository.seedCallCount
        repository.allowSeeding()
        try await coordinator.seedIfNeeded()
        try await coordinator.seedIfNeeded()
        #expect(repository.seedCallCount == attempts + 1)
        #expect(repository.quoteCountAtSuccessfulSeed == 0)
    }

    @Test(arguments: [false, true])
    func concurrentBackfillsShareTheResultAndAllowAnotherRunAfterCompletion(firstFails: Bool) async throws {
        let (gate, release) = AsyncStream<Void>.makeStream()
        let repository = CountingTranslationBackfill(firstFails: firstFails, gate: gate)
        let coordinator = try DatabaseCoordinator(
            modelContainer: self.makeContainer(),
            translationRepositoryFactory: { _, _ in repository },
        )
        let (first, second) = await coordinator.startBackfillPair()
        release.finish()
        await first.value
        await second.value
        #expect(await repository.attempts == 1)
        let expected = firstFails ? 0 : 1
        #expect(await repository.completed == expected)
        await coordinator.backfillTranslations()
        #expect(await repository.attempts == 2)
        #expect(await repository.completed == expected + 1)
    }
}

private extension DatabaseCoordinator {
    /// Hold the seed until both requests have joined the same operation.
    func startSeedPair() -> (Task<Void, Error>, Task<Void, Error>) {
        let first = Task.immediate { try await self.seedIfNeeded() }
        let second = Task.immediate { try await self.seedIfNeeded() }
        return (first, second)
    }

    /// Both calls enter the actor before the test releases the repository.
    func startBackfillPair() -> (Task<Void, Never>, Task<Void, Never>) {
        let first = Task.immediate { await self.backfillTranslations() }
        let second = Task.immediate { await self.backfillTranslations() }
        return (first, second)
    }
}

private actor CountingTranslationBackfill: DatabaseTranslationRepository {
    private let firstFails: Bool
    private let gate: AsyncStream<Void>
    private(set) var attempts = 0
    private(set) var completed = 0

    init(firstFails: Bool, gate: AsyncStream<Void>) {
        self.firstFails = firstFails
        self.gate = gate
    }

    func backfillAllQuotes() async throws {
        self.attempts += 1
        if self.attempts == 1 {
            for await _ in self.gate {}
            if self.firstFails { throw DatabaseMaintenanceError.failed }
        }
        self.completed += 1
    }
}

private final class SuspendedSeed: DatabaseQuoteRepository {
    private let gate: AsyncStream<Void>
    private let firstFails: Bool
    private let attempts = Mutex(0)

    init(gate: AsyncStream<Void>, firstFails: Bool) {
        self.gate = gate
        self.firstFails = firstFails
    }

    var seedCallCount: Int { self.attempts.withLock { $0 } }

    nonisolated(nonsending) func seedIfNeeded() async throws {
        let attempt = self.attempts.withLock { count in
            count += 1
            return count
        }
        if attempt == 1 {
            for await _ in self.gate {}
            if self.firstFails { throw DatabaseSeedError.failed }
        }
    }

    func purgeDeletedQuotes(before cutoffDate: Date) throws -> Int {
        Issue.record("Seeding must not purge archived quotes.")
        return 0
    }
}
