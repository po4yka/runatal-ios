//
//  WidgetRefreshCoordinator.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation
import WidgetKit

@MainActor
protocol WidgetReloading: AnyObject {
    func reloadQuotes()
}

@MainActor
final class SystemWidgetReloader: WidgetReloading {
    func reloadQuotes() {
        WidgetCenter.shared.reloadTimelines(ofKind: AppConstants.widgetKind)
    }
}

/// A successful store mutation invalidates the external widget timeline, coalescing bursts into one reload.
@MainActor
final class WidgetRefreshCoordinator {
    private let reloader: any WidgetReloading
    private var subscriptions: Set<AnyCancellable> = []

    init(reloader: any WidgetReloading, notifications: NotificationCenter = .default) {
        self.reloader = reloader
        // A library commit also covers any preceding translation changes. Only
        // schedule a delayed reload if a cache update is still the latest event.
        let libraryChanges = notifications.publisher(for: .libraryDidChange)
        let cacheUpdates = notifications.publisher(for: .translationCacheUpdated)
            .merge(with: libraryChanges)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .filter { @Sendable note in note.name == .translationCacheUpdated }
        notifications.publisher(for: .preferencesDidChange)
            .filter { @Sendable note in note.userInfo?["affectsWidget"] as? Bool != false }
            .merge(with: libraryChanges)
            .merge(with: cacheUpdates)
            .throttle(for: .milliseconds(150), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.reloader.reloadQuotes() }
            }
            .store(in: &self.subscriptions)
    }
}
