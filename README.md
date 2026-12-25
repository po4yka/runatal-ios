# Runatal

Runatal is an iOS reader for Elder Futhark, Younger Futhark, and Tolkien-inspired Cirth. The Xcode project, schemes, and Swift package keep the name `RunicQuotes`.

## Current Baseline

- Platform: iOS 27.3+
- Toolchain: Xcode 27.3, Swift 6.4 (Swift 6 language mode)
- UI: SwiftUI + WidgetKit
- Storage: SwiftData with ModelActor-isolated persistence
- DI: Needle + generated components
- Build config: XcodeGen via `project.yml`
- Translation data: bundled offline JSON curated in `TranslationCuration/`

## Quick Start

```bash
brew bundle
./scripts/ci/check-tool-versions.sh

xcodegen generate
./scripts/generate-needle.sh

swift build
swift test
swiftlint lint --strict
swiftformat --lint .

open RunicQuotes.xcodeproj
```

For a simulator build from the CLI:

```bash
xcodebuild -scheme RunicQuotes \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.3' \
  build
```

## What Ships

- **Read** opens a passage on first launch. Inspect its runes, check the source, save a bookmark, or share a page.
- **Library** keeps search, bookmarks, collections, packs, the quote editor, and the archive together.
- **Studio** separates transliteration from offline historical translation. Check the evidence and source for each result.
- **Runes** lets you find a sign by name, number, sound, meaning, glyph, or code point.
- **Settings** opens from each tab. Choose the script, font, and colors. Set a daily reminder or preview the six widget sizes.

## Repository Layout

```text
RunicQuotes/
  App/                app entry, lifecycle, entitlements
  Data/               repositories, actors, translation/transliteration engines
  DI/                 Needle components and generated wiring
  Models/             SwiftData models, DTOs, enums
  Resources/          fonts, seed data, localization, translation assets
  Utilities/          themes, logging, helpers
  ViewModels/         screen state and orchestration
  Views/              SwiftUI screens and reusable components

RunicQuotesWidget/    WidgetKit extension, timeline provider, widget views
RunicQuotesTests/     package and unit tests
RunicQuotesUITests/   UI coverage for navigation and translation flows
RunicQuotesWidgetTests/
TranslationCuration/  source-of-truth translation dataset
scripts/              project and asset generation helpers
```

## Documentation

- [docs/PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md): architecture, targets, and workflow map
- [XCODE_SETUP.md](XCODE_SETUP.md): local setup, generators, and troubleshooting
- [WIDGET_SETUP.md](WIDGET_SETUP.md): widget architecture and shared-data behavior
- [PERFORMANCE.md](PERFORMANCE.md): performance goals and runtime strategies
- [docs/translation/IOS_IMPLEMENTATION.md](docs/translation/IOS_IMPLEMENTATION.md): iOS translation runtime and UI behavior
- [docs/translation/IMPLEMENTED_ARCHITECTURE.md](docs/translation/IMPLEMENTED_ARCHITECTURE.md): translation stack architecture
- [docs/translation/CURATION_POLICY.md](docs/translation/CURATION_POLICY.md): curation schema, export flow, and validation rules
- [docs/translation/FUTURE_RESEARCH.md](docs/translation/FUTURE_RESEARCH.md): next research and coverage-expansion backlog
- [TranslationCuration/README.md](TranslationCuration/README.md): source-of-truth dataset package and mirror export process

## Dependency Injection

- Runtime DI uses [Needle](https://github.com/uber/needle) `0.25.1`.
- Generated files live in `RunicQuotes/DI/App/AppNeedleGenerated.swift` and `RunicQuotesWidget/DI/WidgetNeedleGenerated.swift`.
- Regenerate them with `./scripts/generate-needle.sh` after changing any `Component` or `Dependency` declaration.
