# Translation Data Curation Policy

This document describes how translation data is stored, exported, and validated in the repository.

## Source model

The app does not scrape or download linguistic data at runtime.

Curated source extracts are checked into:

- `TranslationCuration/source/translation/`

These checked-in files are the source of truth for runtime translation assets. Generated runtime mirrors are exported into:

- `RunicQuotes/Resources/Translation/`
- optional Android mirror output via `./scripts/export-translation-assets.sh`

## Required asset families

The curated dataset is split into these files:

- `dataset_manifest.json`
- `source_manifest.json`
- `old_norse_lexicon.json`
- `proto_norse_lexicon.json`
- `paradigm_tables.json`
- `grammar_rules.json`
- `name_adaptations.json`
- `fallback_templates.json`
- `younger_phrase_templates.json`
- `elder_attested_forms.json`
- `runic_corpus_refs.json`
- `erebor_tables.json`
- `gold_examples.json`
- `gold_corpus.json`

## Stable identifiers

Every curated row must carry a stable `id`.

This includes:

- lexical entries
- runic corpus references
- phrase templates
- gold examples
- gold corpus benchmarks
- Erebor phrase mappings

Stable ids are required because the app persists provenance and uses `referenceId` in `TranslationProvenanceEntry`.

## Validation rules

Validation in this repo is enforced by the export workflow plus Swift test coverage. The curation policy fails when:

- a required file is missing
- ids or lowercased English lookup keys in the same lexicon are duplicated
- a `sourceId` is unknown
- a strict lexical entry has no citation
- a strict lexical entry is not in a strict inventory
- an ONP-backed entry is missing a lemma authority id
- a template or gold result is missing script, fidelity, or derivation metadata
- a strict provenance row points at a missing source or reference id
- an Erebor phrase mapping points at a missing reference id
- a gold corpus expectation points at an unknown attestation ref

The primary validation coverage lives in:

- `TranslationDatasetValidationTests`
- `TranslationQualityRegressionTests`

The Android mirror can enforce equivalent checks in its own build pipeline after export, but this repository does not rely on a Gradle task for source-of-truth validation.

## Strict mode requirements

`STRICT` output must be backed by one of:

- a gold example
- a curated phrase template
- an attested short form
- a cited lexical entry used in token composition

Each translated word in a runtime composition needs a cited lexical or grammar source. A bare preposition mapping can supply only a readable or decorative approximation. Cited inflections and dictionary forms remain available in strict mode. Literal numbers and punctuation do not require citations.

Strict templates and eligible gold examples require known references to their curated source. A project-authored reconstruction must have an approved inventory and its own reference. It does not establish historical attestation.

If those conditions are not met, the engine must return `UNAVAILABLE`.

## Provenance expectations

Strict results should preserve:

- `sourceId`
- `referenceId` when a stable corpus record exists
- source label and role
- source work
- license metadata
- license note
- attestation status
- lemma authority id when applicable
- regression id
- optional detail or citation text

## Editing guidance

When adding new curated data:

1. edit `TranslationCuration/source/translation/*.json`
2. add or update source metadata in `source_manifest.json`
3. add stable ids, regression ids, and license notes for every new row
4. wire strict rows to citations, inventories, and reference ids
5. export runtime mirrors with `./scripts/export-translation-assets.sh`
6. run `swift test --filter TranslationDatasetValidationTests`
7. run `swift test --filter TranslationQualityRegressionTests`

Do not document speculative modules or future corpora here as if they are already implemented.
