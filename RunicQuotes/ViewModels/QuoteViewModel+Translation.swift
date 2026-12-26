//
//  QuoteViewModel+Translation.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation

extension QuoteViewModel {
    func onTranslationCacheUpdated(for quoteID: UUID?) {
        if let current = self.state.currentQuoteID, let quoteID, current != quoteID {
            return
        }
        self.onLibraryChanged()
    }

    func preferredRunicPresentation(for quote: QuoteRecord, script: RunicScript? = nil) async -> ResolvedRunicPresentation {
        let script = script ?? self.state.currentScript
        let input = RunicPresentationInput(quote: quote, script: script)
        do {
            let cache = try await self.translationProvider.latestTranslation(for: quote.id, script: script)
            return RunicPresentationResolver.resolve(input, currentCache: cache)
        } catch {
            var fallback = RunicPresentationResolver.resolve(input, currentCache: nil)
            fallback.evidenceUnavailable = true
            fallback.warnings.append("Could not load current translation evidence.")
            return fallback
        }
    }

    func preferredRunicText(for quote: QuoteRecord) async -> String {
        await self.preferredRunicPresentation(for: quote).text
    }
}
