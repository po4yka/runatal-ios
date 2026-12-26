//
//  QuoteNavigationCoordinator.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
import Foundation

struct QuoteNavigationRequest: Equatable, Sendable {
    let id: UUID?
    let script: RunicScript?
    let mode: WidgetMode?
    let collection: QuoteCollection?
}

@MainActor
final class QuoteNavigationCoordinator: ObservableObject {
    @Published var selectedTab: AppTab
    @Published var recentlyArchived: QuoteRecord?
    @Published var showsSettings = false
    @Published private(set) var pendingRequest: QuoteNavigationRequest?

    init(selectedTab: AppTab = .home) {
        self.selectedTab = selectedTab
    }

    func open(_ url: URL) {
        guard let link = DeepLink.from(url: url) else { return }
        switch link {
        case .openQuote(let id, let script, let mode, let collection):
            self.openQuote(id: id, script: script, mode: mode, collection: collection)
        case .openDailyQuote(let script):
            self.openQuote(id: nil, script: script, mode: .daily, collection: nil)
        case .nextQuote:
            self.openQuote(id: nil, script: nil, mode: .random, collection: nil)
        case .openSettings:
            self.showsSettings = true
        case .openApp:
            self.showReader()
        }
    }

    func showReader() {
        self.showsSettings = false
        self.selectedTab = .home
    }

    func openQuote(id: UUID?, script: RunicScript?, mode: WidgetMode?, collection: QuoteCollection?) {
        self.pendingRequest = QuoteNavigationRequest(id: id, script: script, mode: mode, collection: collection)
        self.showReader()
    }

    func consumePendingRequest() -> QuoteNavigationRequest? {
        guard let request = self.pendingRequest else { return nil }
        self.pendingRequest = nil
        return request
    }

    static func preview() -> QuoteNavigationCoordinator {
        QuoteNavigationCoordinator()
    }
}
