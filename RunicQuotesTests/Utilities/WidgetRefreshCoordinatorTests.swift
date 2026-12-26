//
//  WidgetRefreshCoordinatorTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.utility))
struct WidgetRefreshCoordinatorTests {
    @Test
    func translationOnlyUpdatesReloadAfterTheBurst() async {
        let notifications = NotificationCenter()
        let reloader = WidgetReloaderSpy()
        let coordinator = WidgetRefreshCoordinator(reloader: reloader, notifications: notifications)
        for _ in 0 ..< 12 {
            notifications.post(name: .translationCacheUpdated, object: nil)
        }
        #expect(await TestSupport.eventually { reloader.count == 1 })
        notifications.post(name: .translationCacheUpdated, object: nil, userInfo: ["quoteID": UUID()])
        #expect(await TestSupport.eventually { reloader.count == 2 })
        withExtendedLifetime(coordinator) {}
    }

    @Test
    func libraryChangeCoversItsCacheUpdateButNotSubsequentBackfill() async throws {
        let notifications = NotificationCenter()
        let reloader = WidgetReloaderSpy()
        let coordinator = WidgetRefreshCoordinator(reloader: reloader, notifications: notifications)
        notifications.post(name: .translationCacheUpdated, object: nil, userInfo: ["quoteID": UUID()])
        notifications.post(name: .libraryDidChange, object: nil)
        #expect(await TestSupport.eventually { reloader.count == 1 })
        try await Task.sleep(for: .milliseconds(750))
        #expect(reloader.count == 1)
        notifications.post(name: .translationCacheUpdated, object: nil)
        #expect(await TestSupport.eventually { reloader.count == 2 })
        withExtendedLifetime(coordinator) {}
    }

    @Test
    func continuousSuccessfulStoreWritesCannotStarveTimelineInvalidation() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let reloader = WidgetReloaderSpy()
        let coordinator = WidgetRefreshCoordinator(reloader: reloader)
        for index in 0 ..< 24 {
            try repository.apply([.decorativeGlyphs(index.isMultiple(of: 2))])
            try await Task.sleep(for: .milliseconds(20))
            if index == 8 {
                #expect(reloader.count >= 1)
            }
        }
        #expect(await TestSupport.eventually { reloader.count > 1 })
        withExtendedLifetime(coordinator) {}
    }

    @Test
    func successfulRealPreferenceAndLibraryWritesReloadWidgetTimeline() async throws {
        let context = try TestSupport.makeModelContext()
        let reloader = WidgetReloaderSpy()
        let coordinator = WidgetRefreshCoordinator(reloader: reloader)
        try SwiftDataUserPreferencesRepository(modelContext: context).apply([.theme(.nordicDawn)])
        #expect(await TestSupport.eventually { reloader.count >= 1 })
        let count = reloader.count
        _ = try SwiftDataQuoteRepository(modelContext: context).createQuote(
            textLatin: "A reading passage",
            author: "Reader",
            source: nil,
            collection: .stoic,
            storedRunic: nil,
            translations: [],
        )
        #expect(await TestSupport.eventually { reloader.count > count })
        withExtendedLifetime(coordinator) {}
    }
}

@MainActor
private final class WidgetReloaderSpy: WidgetReloading {
    var count = 0
    func reloadQuotes() {
        self.count += 1
    }
}
