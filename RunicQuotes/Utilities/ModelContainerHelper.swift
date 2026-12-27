//
//  ModelContainerHelper.swift
//  RunicQuotes
//
//  Created by Claude on 14.11.25.
//

import Foundation
import os
import SwiftData

/// Helper for creating ModelContainers with proper error handling
enum ModelContainerHelper {
    private static let logger = Logger(subsystem: AppConstants.loggingSubsystem, category: "ModelContainer")

    /// Creates a placeholder in-memory ModelContainer for view initialization
    ///
    /// This is used as a temporary container until the environment's context is available.
    /// Primarily used in SwiftUI previews and test setup.
    ///
    /// - Returns: An in-memory ModelContainer
    /// - Warning: This method uses `fatalError` if container creation fails, which should only happen
    ///   if the SwiftData schema is invalid. This is intentional for preview/test code where
    ///   proceeding without a valid container would be meaningless.
    static func createPlaceholderContainer() -> ModelContainer {
        do {
            let schema = Schema([
                Quote.self,
                QuoteSeedReceipt.self,
                UserPreferences.self,
                TranslationRecord.self,
                TranslationBackfillState.self,
            ])

            let config = ModelConfiguration(isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // This should never happen with in-memory containers.
            // If it does, we have a critical schema configuration issue that must be fixed.
            // Since this is used for previews/tests, a fatalError is appropriate - there's
            // no point continuing if the basic data model is broken.
            self.logger.critical("Failed to create placeholder container. This indicates a schema configuration error: \(error.localizedDescription, privacy: .private)")
            fatalError(
                """
                Critical error: Unable to create in-memory ModelContainer.
                Schema configuration is invalid.
                This must be fixed before previews/tests can run.
                """,
            )
        }
    }

    /// Creates a persistent ModelContainer with App Group support.
    /// Used by both the main app and the widget extension.
    static func createMainContainer(configuration: ModelConfiguration? = nil) throws -> ModelContainer {
        let schema = Schema([
            Quote.self,
            QuoteSeedReceipt.self,
            UserPreferences.self,
            TranslationRecord.self,
            TranslationBackfillState.self,
        ])

        #if DEBUG
            if configuration == nil, let storeURL = try UITestPersistentStoreConfigurator.prepareStore() {
                let testConfiguration = ModelConfiguration(schema: schema, url: storeURL)
                return try ModelContainer(for: schema, configurations: [testConfiguration])
            }
        #endif

        let modelConfiguration = configuration ?? ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            groupContainer: .identifier(AppConstants.appGroupIdentifier),
            cloudKitDatabase: .none,
        )

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            self.logger.error("Failed to create container: \(error.localizedDescription, privacy: .private)")
            throw ModelContainerError.failedToCreate(error)
        }
    }

    /// Alias for widget access — delegates to `createMainContainer()`.
    static func createSharedContainer(configuration: ModelConfiguration? = nil) throws -> ModelContainer {
        try self.createMainContainer(configuration: configuration)
    }
}

/// Errors related to ModelContainer creation
enum ModelContainerError: UserFacingError {
    case failedToCreate(Error)
    case containerNotAvailable

    var errorDescription: String? {
        switch self {
        case .failedToCreate:
            "The library could not be opened."
        case .containerNotAvailable:
            "Database is not available"
        }
    }

    var recoverySuggestion: String? {
        "Check available storage and try to open the library again."
    }
}
