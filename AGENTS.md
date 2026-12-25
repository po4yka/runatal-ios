# RunicQuotes

SwiftUI app and WidgetKit extension that show quotes in runic scripts. Versions are in `project.yml` and `Package.swift`.

## Commands

```bash
swift build
swift test --filter <SuiteName>
xcodebuild -scheme <scheme> -destination '<DESTINATION from .github/workflows/ci.yml>' build
swiftformat --lint .
swiftlint lint --strict
```

- `swift build` and `swift test` do not compile `RunicQuotes/App`, the widget, `RunicQuotesWidgetTests` or `RunicQuotesUITests`. For the app and the widget, build the `RunicQuotes` scheme. That `build` does not compile the tests: use `test` or `build-for-testing` with `RunicQuotesCoreCI`, `RunicQuotesWidgetCI` or `RunicQuotesUICI`, which have one test bundle each. Limit the run with `-only-testing:`.
- `RunicQuotes/Models`, `Data` and `Utilities` are also compiled into the widget, so that code must work in an app extension.
- `scripts/ci/check-tool-versions.sh` pins the tool versions. Run it when a formatter, linter or generator gives an unexpected diff.

## Generated files

CI fails if these files differ from the generator output. Change the source, run the generator, and include the output in the change.

| Output | Source | Generator |
|--------|--------|-----------|
| `RunicQuotes.xcodeproj`, and `Info.plist` and `*.entitlements` of the app and the widget | `project.yml`, and each added, moved or deleted file | `xcodegen generate` |
| `*NeedleGenerated.swift` | Needle `Component` and `Dependency` types | `./scripts/generate-needle.sh` |

`RunicQuotes/Resources/Translation` is a copy. CI compares it with the source and checks export safety. Edit `TranslationCuration/source/translation/*.json`, then run `./scripts/export-translation-assets.sh RunicQuotes/Resources/Translation`. For the rules for translation data, read `docs/translation/CURATION_POLICY.md`.

## Architecture

- Screen ViewModels are `@MainActor final class ...: ObservableObject` with one `@Published private(set) var state` struct. This is deliberate: migrate to `@Observable` only when the task asks for it. `AppBootstrapViewModel` and `CreateEditQuoteViewModel` publish other properties; keep them.
- `QuoteProvider`, `TranslationProvider` and `DatabaseCoordinator` are `@ModelActor` types with their own contexts. UI repositories use the main context. Between them, pass `Sendable` records such as `QuoteRecord`, not SwiftData models.
- Views get their ViewModel in `init`, from a Needle component in `RunicQuotes/DI`.
- When you add a `@Model`, add it to each `Schema([` list in the sources and the tests.
- Transliteration (`Data/Transliteration`) maps letters to runes. Translation (`Data/Translation`) is evidence-backed, and strict mode returns "unavailable" when it has no cited evidence. The app and the widget select the runes to show with `RunicPresentationResolver`.

## Conventions

- Log with `os.Logger`, not `print()`.
- Take colors from `AppThemePalette` and spacing from `DesignTokens`. Reuse `Views/Components/`, but not `GlassCard` and `GlassButton`, which no screen uses.
- UI must work at compact width and at the largest accessibility text size; CI tests Studio at that size. Keep each `accessibilityIdentifier` stable, because the UI tests query it. Put the identifier of a control on the control, and make sure that a container identifier does not replace those of its children.
- `swiftformat` writes the file headers.

## Tests

- New unit tests use Swift Testing. XCTest is for UI tests and performance tests. Keep the framework of an existing file.
- Name a `@Test` function for its behavior, without a `test` prefix: `scriptChangeUpdatesState`.
- Mirror the top-level source directory: `ViewModels/FooViewModel.swift` -> `RunicQuotesTests/ViewModels/FooViewModelTests.swift`. Tests for `Data/Repositories` and `Data/Actors` go directly in `RunicQuotesTests/Data/`.
- Tag each suite from `TestTags.swift`. Repository and ViewModel suites are also `.serialized`.
- Use `TestSupport` for containers, seeded data and polling (`eventually`), and `TestDoubles.swift` for error paths.

## Finish a task

- Do the requested change. List other useful work in the reply.
- While you work, run the tests for the code that you changed. At the end, run the format check, the lint and `swift test` one time. CI runs the simulator suites.
- If a check fails because of your change, fix it and continue. If one part is blocked, complete the rest and report the blocker.
- In the reply, name the checks that you ran and those that you did not run.

## Skills

Skills are in `.agents/skills/`, and `.claude/skills/` links to them. These instructions have priority over `swiftui-pro`: use the versions of this project, and apply its style preferences only to code that the task changes.
