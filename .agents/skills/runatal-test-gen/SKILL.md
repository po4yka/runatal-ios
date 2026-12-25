---
name: runatal-test-gen
description: Use when adding unit tests for a ViewModel, repository, provider or data type in RunicQuotes. Not for UI tests or widget tests.
disable-model-invocation: true
---

# Generate unit tests

Before you write a test, read the initializer and the public methods of the type, and the nearest existing suite in `RunicQuotesTests/`.

## Template

```swift
import Foundation
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct QuoteViewModelScriptTests {
    @Test
    func scriptChangeUpdatesState() async throws {
        let viewModel = try makeViewModel()
        viewModel.onAppear()
        #expect(await TestSupport.eventually { !viewModel.state.isLoading })

        viewModel.onScriptChanged(.younger)

        #expect(await TestSupport.eventually {
            viewModel.state.currentScript == .younger && !viewModel.state.isLoading
        })
    }

    // MARK: - Helpers

    private func makeViewModel() throws -> QuoteViewModel {
        let context = try TestSupport.makeModelContext()
        _ = try TestSupport.makeSeededRepository(in: context)
        return QuoteViewModel(
            quoteProvider: QuoteProvider(modelContainer: context.container),
            translationProvider: TranslationProvider(modelContainer: context.container),
            preferencesRepository: SwiftDataUserPreferencesRepository(modelContext: context),
        )
    }
}
```

## Rules

- Use Swift Testing. Use XCTest only for UI tests and `measure` performance tests, and keep the framework of an existing file.
- Name a `@Test` function for its behavior, without a `test` prefix.
- Select the tag from `TestSupport/TestTags.swift`. Repository and ViewModel suites are `.serialized`.
- Get containers and seeded data from `TestSupport`. Do not write a local `Schema`.
- Poll asynchronous state with `TestSupport.eventually`.
- For error paths and exact inputs, use the doubles in `TestSupport/TestDoubles.swift`. `QuoteProvider` takes one through `repositoryFactory:`.
- Put the file where the "Tests" section of `AGENTS.md` says.

Test the behavior that can break: loading, the effect of each public method, error and empty states, and persistence. Do not test raw values or `allCases.count` alone, unless the value is persisted or is part of a contract.

## Done when

- `swift test --filter <SuiteName>` passes.
- `swiftformat <new files>` was run (it writes the file header), and `swiftlint lint --strict` passes.
- `xcodegen generate` was run for the new file.
