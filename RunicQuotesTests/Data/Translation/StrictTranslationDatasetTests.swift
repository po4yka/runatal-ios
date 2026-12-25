//
//  StrictTranslationDatasetTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import XCTest

final class StrictTranslationDatasetTests: XCTestCase {
    private var sourceDirectory: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("TranslationCuration/source/translation")
    }

    func testAllFourteenBundledAssetFamiliesRejectMissingRequiredMetadata() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
        let requirements = [
            ("dataset_manifest.json", ["version"]), ("source_manifest.json", ["sources"]),
            ("old_norse_lexicon.json", ["0", "inventory"]), ("proto_norse_lexicon.json", ["0", "attestationStatus"]),
            ("paradigm_tables.json", ["metadata"]), ("grammar_rules.json", ["pronounFeatures"]),
            ("name_adaptations.json", ["metadata"]), ("fallback_templates.json", ["paraphrasesByStage"]),
            ("erebor_tables.json", ["singleCharacters"]), ("younger_phrase_templates.json", ["0", "resolutionStatus"]),
            ("elder_attested_forms.json", ["0", "inventory"]), ("runic_corpus_refs.json", ["0", "attestationStatus"]),
            ("gold_examples.json", ["0", "results", "0", "confidence"]), ("gold_corpus.json", ["benchmarks"]),
        ]
        XCTAssertEqual(requirements.count, 14)
        for (file, path) in requirements {
            let url = directory.appendingPathComponent(file)
            let original = try Data(contentsOf: url)
            let object = try JSONSerialization.jsonObject(with: original, options: [.mutableContainers])
            try self.remove(path, from: object)
            try JSONSerialization.data(withJSONObject: object).write(to: url)
            XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory), file)
            try original.write(to: url)
        }
    }

    func testUnknownEnumsConfidenceAndDanglingReferencesFailClosed() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        for field in ["inventory", "attestationStatus", "historicalStage"] {
            let url = directory.appendingPathComponent("old_norse_lexicon.json")
            let original = try Data(contentsOf: url)
            let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: original, options: [.mutableContainers]) as? NSMutableArray)
            let row = try XCTUnwrap(rows[0] as? NSMutableDictionary)
            row[field] = "UNVERIFIED_TYPO"
            try JSONSerialization.data(withJSONObject: rows).write(to: url)
            XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory), field)
            try original.write(to: url)
        }
        let goldURL = directory.appendingPathComponent("gold_examples.json")
        let goldOriginal = try Data(contentsOf: goldURL)
        let examples = try XCTUnwrap(JSONSerialization.jsonObject(with: goldOriginal, options: [.mutableContainers]) as? NSMutableArray)
        let example = try XCTUnwrap(examples[0] as? NSMutableDictionary)
        let results = try XCTUnwrap(example["results"] as? NSMutableArray)
        let result = try XCTUnwrap(results[0] as? NSMutableDictionary)
        result["confidence"] = 1.25
        try JSONSerialization.data(withJSONObject: examples).write(to: goldURL)
        XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory))
        try goldOriginal.write(to: goldURL)
        let referencesURL = directory.appendingPathComponent("runic_corpus_refs.json")
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: referencesURL), options: [.mutableContainers]) as? NSMutableArray)
        let row = try XCTUnwrap(rows[0] as? NSMutableDictionary)
        row["sourceId"] = "invented_institution"
        try JSONSerialization.data(withJSONObject: rows).write(to: referencesURL)
        XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory))
    }

    func testStrictTemplatesAndGoldResultsRejectMissingEvidence() throws {
        let mutations: [String: (String, Any)] = [
            "younger_phrase_templates.json": ("inventory", "READABLE_PARAPHRASE"),
            "elder_attested_forms.json": ("referenceIds", [String]()),
            "gold_examples.json": ("provenance", [String]()),
            "old_norse_lexicon.json": ("citations", ["  "]),
        ]
        for (name, mutation) in mutations {
            let (field, value) = mutation
            let directory = try self.copyDataset()
            defer { try? FileManager.default.removeItem(at: directory) }
            let url = directory.appendingPathComponent(name)
            let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.mutableContainers]) as? NSMutableArray)
            let row = try XCTUnwrap(rows.firstObject as? NSMutableDictionary)
            let results = row["results"] as? NSMutableArray
            let record = results?.firstObject as? NSMutableDictionary ?? row
            record[field] = value
            try JSONSerialization.data(withJSONObject: rows).write(to: url)
            XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory), field)
        }
    }

    func testDuplicateEnglishKeysRejectBothLexiconsBeforeEngineCreation() throws {
        for name in ["old_norse_lexicon.json", "proto_norse_lexicon.json"] {
            let directory = try self.copyDataset()
            defer { try? FileManager.default.removeItem(at: directory) }
            let url = directory.appendingPathComponent(name)
            var rows = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
            let english = try XCTUnwrap(rows[0]["english"] as? String)
            rows[1]["english"] = english.uppercased()
            try JSONSerialization.data(withJSONObject: rows).write(to: url)
            XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory), name)
            let service = HistoricalTranslationService(resourceDirectory: directory)
            let result = service.translate(text: "wolf", script: .younger)
            XCTAssertFalse(result.isAvailable)
            XCTAssertTrue(result.userFacingWarnings.contains { $0.contains("data is unavailable") })
        }
    }

    func testMalformedDatasetReturnsUnavailableWithoutStoppingModernTranscription() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("{broken".utf8).write(to: directory.appendingPathComponent("grammar_rules.json"))
        let service = HistoricalTranslationService(resourceDirectory: directory)
        let result = service.translate(text: "wolf", script: .younger)
        XCTAssertEqual(result.resolutionStatus, .unavailable)
        XCTAssertEqual(result.supportLevel, .unsupported)
        XCTAssertTrue(result.glyphOutput.isEmpty)
        XCTAssertTrue(result.userFacingWarnings.contains { $0.contains("data is unavailable") })
        XCTAssertEqual(RunicTransliterator.transliterate("wolf", to: .elder).glyphOutput, "ᚹᛟᛚᚠ")
    }

    func testPositiveNamedCorpusRetainsRealSourcesAfterMetadataCleanup() throws {
        let provider = try AssetTranslationDatasetProvider()
        let service = HistoricalTranslationService()
        XCTAssertEqual(service.translate(text: "Harja", script: .elder, evidenceCap: .attestedOnly).glyphOutput, "ᚺᚨᚱᛃᚨ")
        let synthetic = try XCTUnwrap(provider.runicCorpusReferences().first { $0.id == "cirth_ref_wolf_night" })
        XCTAssertEqual(synthetic.sourceID, "internal_heuristics")
        XCTAssertTrue(synthetic.label.contains("project-authored"))
        XCTAssertFalse(service.translate(text: "The wolf hunts at night", script: .elder).isAvailable)
    }

    func testValidMetadataWithLatinGoldGlyphFailsStrictInventoryAtServiceBoundary() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("gold_examples.json")
        let examples = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.mutableContainers]) as? NSMutableArray)
        let example = try XCTUnwrap(examples.firstObject as? NSMutableDictionary)
        let results = try XCTUnwrap(example["results"] as? NSMutableArray)
        let result = try XCTUnwrap(results.firstObject as? NSMutableDictionary)
        result["glyphOutput"] = "LATIN"
        try JSONSerialization.data(withJSONObject: examples).write(to: url)
        _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
        let output = HistoricalTranslationService(resourceDirectory: directory).translate(text: "The wolf hunts at night", script: .younger)
        XCTAssertEqual(output.resolutionStatus, .unavailable)
        XCTAssertTrue(output.glyphOutput.isEmpty)
        XCTAssertTrue(output.tokenBreakdown.isEmpty)
        XCTAssertTrue(output.userFacingWarnings.contains { $0.contains("unsupported rune glyphs") })
    }

    func testValidMetadataWithUnknownLexicalLetterFailsStrictInventoryAtServiceBoundary() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("old_norse_lexicon.json")
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.mutableContainers]) as? NSMutableArray)
        let negation = try XCTUnwrap(rows.compactMap { $0 as? NSMutableDictionary }.first { $0["english"] as? String == "not" })
        negation["lemma"] = "λ"
        try JSONSerialization.data(withJSONObject: rows).write(to: url)
        _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
        let service = HistoricalTranslationService(resourceDirectory: directory)
        let output = service.translate(text: "not", script: .younger)
        XCTAssertEqual(output.resolutionStatus, .unavailable)
        XCTAssertEqual(output.unresolvedTokens, ["λ"])
        XCTAssertTrue(output.glyphOutput.isEmpty)
        XCTAssertTrue(output.userFacingWarnings.contains { $0.contains("unsupported rune glyphs") })
        XCTAssertEqual(service.translate(text: "wolf 2 👩‍💻", script: .younger).glyphOutput, "ᚢᛚᚠᚱ 2 👩‍💻")
    }

    func testAttestedOnlyReadableAndDecorativeRequestsRejectLatinGoldGlyphs() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("gold_examples.json")
        let original = try Data(contentsOf: url)
        for fidelity in [TranslationFidelity.readable, .decorative] {
            let examples = try XCTUnwrap(JSONSerialization.jsonObject(with: original, options: [.mutableContainers]) as? NSMutableArray)
            let example = try XCTUnwrap(examples.firstObject as? NSMutableDictionary)
            let results = try XCTUnwrap(example["results"] as? NSMutableArray)
            let result = try XCTUnwrap(results.firstObject as? NSMutableDictionary)
            result["fidelity"] = fidelity.rawValue
            result["glyphOutput"] = "LATIN"
            result["resolutionStatus"] = "ATTESTED"
            result["evidenceTier"] = "ATTESTED"
            try JSONSerialization.data(withJSONObject: examples).write(to: url)
            _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
            let output = HistoricalTranslationService(resourceDirectory: directory).translate(
                text: "The wolf hunts at night", script: .younger, fidelity: fidelity, evidenceCap: .attestedOnly,
            )
            XCTAssertEqual(output.resolutionStatus, .unavailable)
            XCTAssertTrue(output.glyphOutput.isEmpty)
            XCTAssertTrue(output.userFacingWarnings.contains { $0.contains("unsupported rune glyphs") })
        }
    }

    func testAttestedOnlyRetainsThreeNamedInscriptionsAcrossEveryFidelity() {
        let service = HistoricalTranslationService()
        let examples: [(String, RunicScript)] = [
            ("I, Hlewagastiz Holtijaz, made the horn.", .elder),
            ("Harja", .elder),
            ("King Harald ordered these monuments made in memory of Gorm, his father, and Thyra, his mother.", .younger),
        ]
        for fidelity in TranslationFidelity.allCases {
            for (text, script) in examples {
                let result = service.translate(text: text, script: script, fidelity: fidelity, evidenceCap: .attestedOnly)
                XCTAssertTrue(result.isAvailable, text)
                XCTAssertEqual(result.evidenceTier, .attested)
            }
            XCTAssertFalse(service.translate(
                text: "King Gorm made this monument in memory of Thyra, his wife, Denmark's adornment.",
                script: .younger, fidelity: fidelity, evidenceCap: .attestedOnly,
            ).isAvailable)
        }
    }

    func testGovernedPrepositionLeavesRequireKnownSourceAndNonemptyCitation() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("grammar_rules.json")
        let original = try Data(contentsOf: url)
        for malformedSource in [true, false] {
            let document = try XCTUnwrap(JSONSerialization.jsonObject(with: original, options: [.mutableContainers]) as? NSMutableDictionary)
            let rules = try XCTUnwrap(document["governedPrepositions"] as? NSMutableDictionary)
            let rule = try XCTUnwrap(rules.allValues.first as? NSMutableDictionary)
            if malformedSource {
                rule["sourceId"] = "unknown_authority"
            } else {
                rule["citations"] = ["  "]
            }
            try JSONSerialization.data(withJSONObject: document).write(to: url)
            XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory))
        }
    }

    func testYoungerGoldAndBenchmarkVariantsAreValidatedWithoutApplyingThemToCirth() throws {
        let directory = try self.copyDataset()
        defer { try? FileManager.default.removeItem(at: directory) }
        let goldURL = directory.appendingPathComponent("gold_examples.json")
        let goldOriginal = try Data(contentsOf: goldURL)
        let gold = try XCTUnwrap(JSONSerialization.jsonObject(with: goldOriginal, options: [.mutableContainers]) as? NSMutableArray)
        let example = try XCTUnwrap(gold.firstObject as? NSMutableDictionary)
        let results = try XCTUnwrap(example["results"] as? NSMutableArray)
        let younger = try XCTUnwrap(results.firstObject as? NSMutableDictionary)
        younger["requestedVariant"] = "MISSPELLED_VARIANT"
        try JSONSerialization.data(withJSONObject: gold).write(to: goldURL)
        XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory))
        try goldOriginal.write(to: goldURL)
        let corpusURL = directory.appendingPathComponent("gold_corpus.json")
        let corpusOriginal = try Data(contentsOf: corpusURL)
        let corpus = try XCTUnwrap(JSONSerialization.jsonObject(with: corpusOriginal, options: [.mutableContainers]) as? NSMutableDictionary)
        let benchmarks = try XCTUnwrap(corpus["benchmarks"] as? NSMutableArray)
        let benchmark = try XCTUnwrap(benchmarks.firstObject as? NSMutableDictionary)
        let expectations = try XCTUnwrap(benchmark["expectations"] as? NSMutableArray)
        let expectation = try XCTUnwrap(expectations.firstObject as? NSMutableDictionary)
        expectation["requestedVariant"] = "MISSPELLED_VARIANT"
        try JSONSerialization.data(withJSONObject: corpus).write(to: corpusURL)
        XCTAssertThrowsError(try AssetTranslationDatasetProvider(resourceDirectory: directory))
        try corpusOriginal.write(to: corpusURL)
        let cirth = try XCTUnwrap(results.lastObject as? NSMutableDictionary)
        younger["requestedVariant"] = "LONG_BRANCH"
        cirth["requestedVariant"] = "CIRTH_MODE"
        try JSONSerialization.data(withJSONObject: gold).write(to: goldURL)
        _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
    }

    private func copyDataset() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for url in try FileManager.default.contentsOfDirectory(at: self.sourceDirectory, includingPropertiesForKeys: nil) where url.pathExtension == "json" {
            try FileManager.default.copyItem(at: url, to: directory.appendingPathComponent(url.lastPathComponent))
        }
        return directory
    }

    private func remove(_ path: [String], from object: Any) throws {
        var current = object
        for component in path.dropLast() {
            if let index = Int(component), let array = current as? NSMutableArray {
                current = array[index]
            } else if let dictionary = current as? NSMutableDictionary, let next = dictionary[component] {
                current = next
            } else {
                throw TranslationDatasetError.invalidMetadata("Test path does not exist")
            }
        }
        let dictionary = try XCTUnwrap(current as? NSMutableDictionary)
        try dictionary.removeObject(forKey: XCTUnwrap(path.last))
    }
}
