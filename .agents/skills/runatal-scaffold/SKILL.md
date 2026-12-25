---
name: runatal-scaffold
description: Use when adding a new screen or feature module to RunicQuotes. Creates the ViewModel, View, DI component and tests. Not for changes to existing files.
disable-model-invocation: true
---

# Scaffold a feature

The Archive feature is the reference: `ArchiveViewModel`, `ArchiveView`, `ArchiveFeatureComponent`, `ArchiveViewModelTests`. If a template below differs from it, follow the code and correct the template.

Replace `<Name>` with the feature name. Inject only what the feature needs: `QuoteProvider`, `TranslationProvider`, `any UserPreferencesRepository` or `any QuoteRepository`. The templates use `QuoteProvider`.

## 1. ViewModel: `RunicQuotes/ViewModels/<Name>ViewModel.swift`

```swift
import Combine
import Foundation

/// ViewModel for the <name> screen.
@MainActor
final class <Name>ViewModel: ObservableObject {
    // MARK: - State

    struct State {
        var quotes: [QuoteRecord] = []
        var isLoading = true
        var errorMessage: String?
    }

    @Published private(set) var state = State()

    // MARK: - Dependencies

    private let quoteProvider: QuoteProvider

    // MARK: - Initialization

    init(quoteProvider: QuoteProvider) {
        self.quoteProvider = quoteProvider
    }

    // MARK: - Public API

    func onAppear() {
        Task { await self.load() }
    }

    // MARK: - Private

    private func load() async {
        self.state.isLoading = true
        self.state.errorMessage = nil
        defer { self.state.isLoading = false }
        do {
            self.state.quotes = try await self.quoteProvider.readingLibraryQuotes()
        } catch {
            self.state.errorMessage = "Failed to load quotes: \(error.localizedDescription)"
        }
    }
}

// MARK: - Preview Helper

extension <Name>ViewModel {
    static func preview() -> <Name>ViewModel {
        let container = ModelContainerHelper.createPlaceholderContainer()
        return <Name>ViewModel(quoteProvider: QuoteProvider(modelContainer: container))
    }
}
```

## 2. View: `RunicQuotes/Views/<Name>View.swift`

```swift
import SwiftUI

/// Displays the <name> screen.
struct <Name>View: View {
    @StateObject private var viewModel: <Name>ViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    // MARK: - Initialization

    init(viewModel: <Name>ViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    // MARK: - Body

    var body: some View {
        LiquidListScaffold(palette: self.palette) {
            if let error = self.viewModel.state.errorMessage {
                Text(error).foregroundStyle(self.palette.error)
            }
            if self.viewModel.state.isLoading {
                ProgressView()
            } else {
                ForEach(self.viewModel.state.quotes, id: \.id) { quote in
                    Text(quote.textLatin).foregroundStyle(self.palette.primaryText)
                }
            }
        }
        .navigationTitle("<Name>")
        .task { self.viewModel.onAppear() }
    }
}

#Preview {
    NavigationStack {
        <Name>View(viewModel: .preview())
    }
}
```

`LiquidListScaffold` is for lists. For other screens, see `LiquidContentScaffold`.

## 3. DI component: `RunicQuotes/DI/App/<Name>FeatureComponent.swift`

```swift
import NeedleFoundation

protocol <Name>FeatureDependency: Dependency {}

@MainActor
final class <Name>FeatureComponent: Component<<Name>FeatureDependency> {
    private let quoteProvider: QuoteProvider

    init(parent: Scope, quoteProvider: QuoteProvider) {
        self.quoteProvider = quoteProvider
        super.init(parent: parent)
    }

    var viewModel: <Name>ViewModel {
        <Name>ViewModel(quoteProvider: self.quoteProvider)
    }

    func view() -> <Name>View {
        <Name>View(viewModel: self.viewModel)
    }
}
```

Create the component in `AppRootComponent`. If another feature opens the screen, add a builder to `FeatureBuilders.swift`, as `ArchiveViewBuilder` does.

## 4. Tests: `RunicQuotesTests/ViewModels/<Name>ViewModelTests.swift`

```swift
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct <Name>ViewModelTests {
    @Test
    func onAppearLoadsQuotes() async throws {
        let repository = TestQuoteRepository()
        let record = TestSupport.makeQuoteRecord()
        repository.quoteByID = [record.id: record]
        let viewModel = try <Name>ViewModel(quoteProvider: QuoteProvider(
            modelContainer: TestSupport.makeModelContainer(),
            repositoryFactory: { _ in repository },
        ))

        viewModel.onAppear()

        #expect(await TestSupport.eventually { !viewModel.state.isLoading })
        #expect(viewModel.state.quotes.map(\.id) == [record.id])
    }
}
```

## Done when

- The screen opens from the app through its DI component.
- `./scripts/generate-needle.sh` and `xcodegen generate` were run, and their output is part of the change.
- `swiftformat <new files>` was run (it writes the file header), and `swiftlint lint --strict` passes.
- `swift test --filter <Name>ViewModelTests` passes, and the `RunicQuotes` scheme builds.
