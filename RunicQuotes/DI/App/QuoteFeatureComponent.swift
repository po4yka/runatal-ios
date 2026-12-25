//
//  QuoteFeatureComponent.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import NeedleFoundation

protocol QuoteFeatureDependency: Dependency {}

@MainActor
final class QuoteFeatureComponent: Component<QuoteFeatureDependency> {
    private let quoteProvider: QuoteProvider
    private let translationProvider: TranslationProvider
    private let preferencesRepository: SwiftDataUserPreferencesRepository
    private let createEditQuoteViewBuilder: CreateEditQuoteViewBuilder

    init(
        parent: Scope,
        quoteProvider: QuoteProvider,
        translationProvider: TranslationProvider,
        preferencesRepository: SwiftDataUserPreferencesRepository,
        createEditQuoteViewBuilder: CreateEditQuoteViewBuilder,
    ) {
        self.quoteProvider = quoteProvider
        self.translationProvider = translationProvider
        self.preferencesRepository = preferencesRepository
        self.createEditQuoteViewBuilder = createEditQuoteViewBuilder
        super.init(parent: parent)
    }

    var viewModel: QuoteViewModel {
        shared { self.makeViewModel() }
    }

    private func makeViewModel() -> QuoteViewModel {
        QuoteViewModel(
            quoteProvider: self.quoteProvider,
            translationProvider: self.translationProvider,
            preferencesRepository: self.preferencesRepository,
        )
    }

    func view(passageID: UUID? = nil) -> QuoteView {
        QuoteView(
            viewModel: passageID == nil ? self.viewModel : self.makeViewModel(),
            passageID: passageID,
            createEditQuoteViewBuilder: self.createEditQuoteViewBuilder,
        )
    }
}
