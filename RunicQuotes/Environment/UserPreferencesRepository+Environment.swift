//
//  UserPreferencesRepository+Environment.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI
import Synchronization

enum PreviewUserPreferencesRepository {
    static let shared: any UserPreferencesRepository = InMemoryUserPreferencesRepository()
}

extension EnvironmentValues {
    @Entry var userPreferencesRepository: any UserPreferencesRepository = PreviewUserPreferencesRepository.shared
}

private final class InMemoryUserPreferencesRepository: UserPreferencesRepository {
    private let snapshotValue = Mutex(UserPreferencesSnapshot())

    func snapshot() throws -> UserPreferencesSnapshot {
        self.snapshotValue.withLock { $0 }
    }

    func apply(_ mutations: [UserPreferencesMutation]) throws -> UserPreferencesSnapshot {
        try self.snapshotValue.withLock { current in
            var updated = current
            for mutation in mutations {
                try mutation.apply(to: &updated)
            }
            current = updated
            return updated
        }
    }
}
