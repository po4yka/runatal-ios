//
//  AppBootstrapViewModel.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation

protocol AppDatabasePreparing: Sendable {
    func seedIfNeeded() async throws
    func purgeExpiredQuotes() async throws
    func backfillTranslations() async
}

extension DatabaseCoordinator: AppDatabasePreparing {}

enum AppBootstrapPhase: Equatable {
    case loading
    case ready
    case failed(String)
}

@MainActor
final class AppBootstrapViewModel: ObservableObject {
    @Published private(set) var phase: AppBootstrapPhase = .loading
    @Published private(set) var pendingURLs: [URL] = []
    private let database: any AppDatabasePreparing
    private var preparation: Task<Void, Never>?
    private var maintenanceTask: Task<Void, Never>?

    init(database: any AppDatabasePreparing) {
        self.database = database
    }

    func prepare() async {
        guard self.phase != .ready else { return }
        if let preparation {
            await preparation.value
            return
        }

        // Closing the window that started preparation must not strand the other windows.
        let task = Task { await self.prepareLibrary() }
        self.preparation = task
        await task.value
    }

    private func prepareLibrary() async {
        defer { self.preparation = nil }
        self.phase = .loading
        do {
            try await self.database.seedIfNeeded()
            try await self.database.purgeExpiredQuotes()
            self.phase = .ready
            let database = self.database
            self.maintenanceTask = Task(priority: .utility) {
                await database.backfillTranslations()
            }
        } catch {
            self.phase = .failed(error.localizedDescription)
        }
    }

    func enqueue(_ url: URL) {
        self.pendingURLs.append(url)
    }

    func consumePendingURLs() -> [URL] {
        guard self.phase == .ready, !self.pendingURLs.isEmpty else { return [] }
        let queued = self.pendingURLs
        self.pendingURLs.removeAll()
        return queued
    }
}
