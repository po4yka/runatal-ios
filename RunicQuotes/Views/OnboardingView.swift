//
//  OnboardingView.swift
//  RunicQuotes
//
//  Created by Claude on 13.02.26.
//

import SwiftUI

/// Readers can compare scripts in Settings at any time. Reading is available before selection.
struct OnboardingView: View {
    @Environment(\.userPreferencesRepository) private var preferencesRepository
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @State private var saveFailed = false
    var selectedScript: RunicScript = .elder
    let onComplete: () -> Void

    var body: some View {
        SettingsScriptSectionView(
            selectedScript: self.selectedScript,
            palette: .themed(self.runicTheme, for: self.colorScheme),
        ) { script in
            guard script != self.selectedScript else { return }
            do {
                try self.finish(script: script, repository: self.preferencesRepository)
            } catch {
                self.saveFailed = true
            }
        }
        .sensoryFeedback(.selection, trigger: self.selectedScript)
        .alert("Could not save your script", isPresented: self.$saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your previous script is still selected. Try again.")
        }
    }

    func finish(script: RunicScript, repository: any UserPreferencesRepository) throws {
        try repository.apply([.script(script)])
        self.onComplete()
    }
}
