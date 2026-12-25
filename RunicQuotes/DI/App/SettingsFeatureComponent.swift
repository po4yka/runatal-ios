//
//  SettingsFeatureComponent.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import NeedleFoundation

protocol SettingsFeatureDependency: Dependency {}

@MainActor
final class SettingsFeatureComponent: Component<SettingsFeatureDependency> {
    private let preferencesRepository: SwiftDataUserPreferencesRepository

    init(
        parent: Scope,
        preferencesRepository: SwiftDataUserPreferencesRepository,
    ) {
        self.preferencesRepository = preferencesRepository
        super.init(parent: parent)
    }

    var viewModel: SettingsViewModel {
        shared {
            SettingsViewModel(preferencesRepository: self.preferencesRepository)
        }
    }

    func view() -> SettingsView {
        SettingsView(
            viewModel: self.viewModel,
        )
    }
}
