# Performance

Performance goals and implementation notes for RunicQuotes.

## Engineering Goals

These are maintenance targets, not hard product guarantees:

| Area | Goal |
| --- | --- |
| Cold app launch | Keep startup work off the main thread |
| Quote rendering | Maintain smooth 60 FPS interaction on supported devices |
| Widget timeline generation | Stay on a fast local-data path with no network dependency |
| Translation generation | Asset-backed, deterministic, and fully offline |
| Store access | Keep quote and cache fetches local and narrowly scoped |

## Startup Strategy

- `LibraryStore.open()` creates the persistent container and model actors off the main actor. All windows share the store. A failed open keeps edits disabled until a retry succeeds.
- Show the loading state while the store opens. Wait for seed and purge before opening a passage. On a repeat launch, fetch only candidates for migration and skip unchanged writes.
- Translation backfill runs at utility priority. Fetch at most one batch plus one row to detect the end. Save each batch independently. Notify observers once per run, including after partial progress.
- The first request for an engine or its version loads the validated translation data. The app and the widget each reuse one bundled engine factory per process. Custom datasets stay independent.

## Translation Runtime

- Translation is fully offline and bundled with the app.
- Decoded dataset payloads are cached in memory to avoid repeated JSON parsing.
- Strict-mode generation refuses unsupported output rather than spending work on speculative fallbacks.
- Gold-corpus regression tests keep performance work from weakening output quality guarantees.

## UI Rendering

- Search filters lightweight library rows outside the main actor. Cancel obsolete searches and publish the query with its matching rows. Read the full record when the reader opens a passage.
- Track the windows that show the widget preview. Stop preview work when the last one closes.
- Render share cards within the bitmap budget, then encode PNG data off the main actor when the reader saves an image.
- Quote and translation surfaces derive presentation from lightweight state structs.
- Runic output uses bundled fonts with script-aware rendering paths.
- The app relies on native SwiftUI materials, gradients, and transitions rather than custom rendering pipelines.

## Data Access

- `QuoteProvider` and `TranslationProvider` serialize access through actors instead of manual locking.
- `QuoteRepository` and `TranslationRepository` keep fetches scoped to the current quote, script, or cache key.
- Translation cache entries are keyed by quote, script, fidelity, variant, engine version, and dataset version to avoid expensive ambiguity at read time.

## Widgets

- Reuse a successful container open for the life of the extension process. Retry failed opens. Read current preferences once per request.
- Select one passage for a snapshot and at most two for a timeline. Filter personal passages before counting or selecting rows. Fetch current translations for the selected IDs together.
- `Daily` mode computes the next refresh at midnight.
- `Random` mode refreshes hourly.
- Timeline entries are lightweight and derived from already-local quote data.

## What to Measure

When performance changes matter, check:

- app cold launch after a clean install
- first translation request after launch
- repeated translation requests with a warm dataset cache
- quote switching and script switching on the home screen
- widget timeline generation and refresh behavior

## Measurement protocol

- Use the same build configuration, simulator model and OS for both revisions. Record other build activity on the host.
- Run `RunicQuotesUITests/testLaunchPerformance` and `testTabSwitchingPerformance` with the `RunicQuotesUICI` scheme. The launch test resets its private store. It measures the system launch metric. Check the first readable passage separately with `testCleanLaunchShowsMainQuoteWithoutFallbackBanner`.
- Compare process CPU time, wakeups and physical footprint at the same interval after launch. Separate empty stores from populated stores. Capture a memory graph after closing the screens under test and inspect app-owned paths.
- For the widget, seed a persistent store and install all bundled packs. Generate daily timelines for one fixed date. Check both IDs against library order before comparing the first run and repeated runs.
- Use Power Profiler on the same physical device to measure battery impact. Simulator CPU time and wakeups only describe work.

## Practical Validation

Use the normal repo checks first:

```bash
swift test
swiftlint lint --strict
swiftformat --lint .
xcodebuild -scheme RunicQuotes \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.3' \
  build
```

For targeted translation work, also run:

```bash
swift test --filter TranslationDatasetValidationTests
swift test --filter TranslationQualityRegressionTests
swift test --filter HistoricalTranslationServiceTests
```
