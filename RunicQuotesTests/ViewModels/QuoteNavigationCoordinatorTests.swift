//
//  QuoteNavigationCoordinatorTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct QuoteNavigationCoordinatorTests {
    @Test
    func windowsKeepDifferentScreenModelsAndShareOneStore() throws {
        #if SWIFT_PACKAGE
            registerProviderFactories()
        #endif
        let root = try AppRootComponent(store: LibraryStore(modelContainer: TestSupport.makeModelContainer()))
        let firstReader = root.quoteFeatureComponent
        let secondReader = root.quoteFeatureComponent
        #expect(firstReader.viewModel === firstReader.viewModel)
        #expect(firstReader.viewModel !== secondReader.viewModel)
        #expect(root.searchFeatureComponent.viewModel !== root.searchFeatureComponent.viewModel)
        #expect(root.settingsFeatureComponent.viewModel !== root.settingsFeatureComponent.viewModel)
        #expect(root.quoteProvider === root.quoteProvider)
        #expect(root.bootstrapViewModel === root.bootstrapViewModel)
    }

    @Test
    func releasingWindowBuildersReleasesTheStoreOwner() throws {
        weak var owner: AppRootComponent?
        do {
            let root = try AppRootComponent(store: LibraryStore(modelContainer: TestSupport.makeModelContainer()))
            owner = root
            _ = root.createEditQuoteViewBuilder
            _ = root.translationViewBuilder
            _ = root.archiveViewBuilder
        }
        #expect(owner == nil)
    }

    @Test
    func widgetRouteTargetsOnlyTheReceivingWindow() throws {
        let first = QuoteNavigationCoordinator(selectedTab: .search)
        let second = QuoteNavigationCoordinator(selectedTab: .studio)
        first.open(DeepLink.openSettings.url)
        second.open(DeepLink.openSettings.url)
        let id = UUID()
        first.open(DeepLink.openQuote(id: id, script: .cirth, mode: .daily, collection: .stoic).url)

        #expect(!first.showsSettings)
        #expect(first.selectedTab == .home)
        #expect(first.consumePendingRequest() == QuoteNavigationRequest(id: id, script: .cirth, mode: .daily, collection: .stoic))
        #expect(second.selectedTab == .studio)
        #expect(second.showsSettings)
        #expect(second.pendingRequest == nil)
        try second.open(#require(URL(string: "https://example.org/next")))
        try second.open(#require(URL(string: "runicquotes://unknown")))
        try second.open(#require(URL(string: "runicquotes://next?invalid=1")))
        #expect(second.pendingRequest == nil)
        #expect(second.showsSettings)
        #expect(second.selectedTab == .studio)
        second.open(DeepLink.openApp.url)
        #expect(!second.showsSettings)
        #expect(second.selectedTab == .home)
    }

    @Test
    func emptyConsumptionDoesNotPublishAnotherPendingRequest() {
        let coordinator = QuoteNavigationCoordinator()
        var publications: [QuoteNavigationRequest?] = []
        let observation = coordinator.$pendingRequest.dropFirst().sink { request in
            publications.append(request)
        }
        defer { observation.cancel() }

        #expect(coordinator.consumePendingRequest() == nil)
        #expect(publications.isEmpty)
    }

    @Test
    func aPendingRoutePublishesItsConsumptionOnlyOnce() throws {
        let coordinator = QuoteNavigationCoordinator()
        var publications: [QuoteNavigationRequest?] = []
        let observation = coordinator.$pendingRequest.dropFirst().sink { request in
            publications.append(request)
        }
        defer { observation.cancel() }

        coordinator.openQuote(id: UUID(), script: .cirth, mode: .random, collection: .stoic)
        let request = try #require(coordinator.pendingRequest)
        #expect(coordinator.consumePendingRequest() == request)
        #expect(coordinator.consumePendingRequest() == nil)
        #expect(publications == [request, nil])
    }

    @Test
    func homeSubscriberDoesNotFeedEmptyConsumptionBackIntoItself() {
        let coordinator = QuoteNavigationCoordinator()
        var callbacks = 0
        let observation = coordinator.$pendingRequest.receive(on: RunLoop.main).sink { _ in
            callbacks += 1
            // Bound a broken feedback loop so this regression fails instead of hanging the suite.
            if callbacks <= 3 {
                _ = coordinator.consumePendingRequest()
            }
        }
        defer { observation.cancel() }

        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        #expect(callbacks == 1)
    }

    @Test
    func routeStaysPendingUntilHomeExplicitlyConsumesIt() throws {
        let coordinator = QuoteNavigationCoordinator()
        let id = UUID()
        coordinator.openQuote(id: id, script: .cirth, mode: .random, collection: .stoic)
        let pending = try #require(coordinator.pendingRequest)
        #expect(pending.id == id)
        #expect(pending.script == .cirth)
        #expect(pending.collection == .stoic)
        #expect(coordinator.consumePendingRequest() == pending)
        #expect(coordinator.consumePendingRequest() == nil)
    }

    @Test
    func latestRouteWinsBeforeHomeMountsAndDailyRouteDoesNotFreezePreferences() {
        let coordinator = QuoteNavigationCoordinator()
        coordinator.openQuote(id: UUID(), script: .cirth, mode: .random, collection: .tolkien)
        coordinator.openQuote(id: nil, script: nil, mode: .daily, collection: nil)
        let request = coordinator.consumePendingRequest()
        #expect(request?.id == nil)
        #expect(request?.script == nil)
        #expect(request?.collection == nil)
        #expect(request?.mode == .daily)
    }
}

extension QuoteNavigationCoordinatorTests {
    @Test
    func dailyAndNextLinksReplaceStaleReaderContextAndDismissSettings() {
        let coordinator = QuoteNavigationCoordinator(selectedTab: .studio)
        coordinator.openQuote(id: UUID(), script: .cirth, mode: .random, collection: .tolkien)
        coordinator.showsSettings = true
        coordinator.open(DeepLink.openDailyQuote(script: .younger).url)
        #expect(!coordinator.showsSettings)
        #expect(coordinator.selectedTab == .home)
        #expect(coordinator.consumePendingRequest() == QuoteNavigationRequest(id: nil, script: .younger, mode: .daily, collection: nil))
        coordinator.open(DeepLink.nextQuote.url)
        #expect(coordinator.consumePendingRequest() == QuoteNavigationRequest(id: nil, script: nil, mode: .random, collection: nil))
        #expect(coordinator.consumePendingRequest() == nil)
    }
}
