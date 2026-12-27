//
//  TranslationDatasetIntegrityTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.tags(.dataset))
struct TranslationDatasetIntegrityTests {
    #if os(iOS)
        @Test(arguments: ["Translation", "Resources/Translation", ""])
        func appBundleFindsAllSupportedDatasetLayoutsAndRejectsAnIncompleteCopy(layout: String) throws {
            let files = FileManager.default
            let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("TranslationCuration/source/translation")
            let url = files.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("bundle")
            let destination = layout.isEmpty ? url : url.appendingPathComponent(layout, isDirectory: true)
            try files.createDirectory(at: destination, withIntermediateDirectories: true)
            defer { try? files.removeItem(at: url) }
            let manifest = "dataset_manifest.json"
            try files.copyItem(at: source.appendingPathComponent(manifest), to: destination.appendingPathComponent(manifest))
            let bundle = try #require(Bundle(url: url))
            do {
                _ = try AssetTranslationDatasetProvider(bundle: bundle)
                Issue.record("Accepted an incomplete dataset")
            } catch TranslationDatasetError.missingResource(let missing) {
                #expect(missing == "old_norse_lexicon.json")
            }
        }
    #endif

    @Test(arguments: ["evidenceTier", "supportLevel"])
    func goldExamplesRequireExplicitValidEvidenceAndSupport(field: String) throws {
        for value in [NSNull(), "UNVERIFIED"] as [Any] {
            try self.withAsset("gold_examples", path: "0.results.0.\(field)", value: value) { directory in
                #expect(throws: DecodingError.self) {
                    _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
                }
                let service = HistoricalTranslationService(resourceDirectory: directory)
                let result = service.translate(text: "The wolf hunts at night", script: .younger)
                #expect(result.resolutionStatus == .unavailable)
                #expect(result.glyphOutput.isEmpty)
                #expect(result.datasetVersion == "dataset-unavailable")
            }
        }
    }

    @Test
    func missingManifestIdentifiesTheMissingAsset() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            _ = try AssetTranslationDatasetProvider(resourceDirectory: missing)
            Issue.record("Accepted a missing dataset")
        } catch let error as TranslationDatasetError {
            #expect(error.errorDescription == "Missing translation asset: dataset_manifest.json")
        }
    }

    @Test(arguments: [
        ("source_manifest", "sources.0.url", "invalid", "Source attribution is incomplete"),
        ("old_norse_lexicon", "0.inflectionSourceId", "unknown", "Unknown inflection source"),
        ("old_norse_lexicon", "0.objectCase", "LOCATIVE", "Unknown governed object case"),
        ("grammar_rules", "metadata.sourceId", "unknown", "Rule inventory lacks source metadata"),
        ("grammar_rules", "metadata.inventory", "READABLE_PARAPHRASE", "Strict grammar and transcription require eligible inventories"),
        ("erebor_tables", "metadata.inventory", "DECORATIVE_FALLBACK", "Strict grammar and transcription require eligible inventories"),
        ("dataset_manifest", "generatedAt", "2026-1-1", "Dataset manifest is incomplete"),
    ])
    func inconsistentMetadataRejectsTheWholeDataset(file: String, path: String, value: String, reason: String) throws {
        try self.withAsset(file, path: path, value: value) { directory in
            try self.expectInvalidMetadata(in: directory, reason: reason)
        }
    }

    @Test
    func unknownInflectionKeyCannotPassAsACitedNounForm() throws {
        try self.withAsset("old_norse_lexicon", path: "0.nounForms", value: ["LOCATIVE_SINGULAR": "úlfr"]) { directory in
            try self.expectInvalidMetadata(in: directory, reason: "Unknown inflection key")
        }
    }

    @Test(arguments: [
        ("grammar_rules", "pronounFeatures.he.number", "DUAL", "Unknown personal-pronoun features"),
        ("grammar_rules", "pronounFeatures.he.gender", "UNKNOWN", "Unknown personal-pronoun features"),
        ("grammar_rules", "governedPrepositions.in.grammaticalCase", "LOCATIVE", "Unknown preposition case"),
        ("gold_examples", "0.results.0.script", "UNKNOWN", "Unknown translation script"),
        ("gold_examples", "0.results.0.requestedVariant", "UNKNOWN", "Unknown Younger Futhark variant"),
    ])
    func unknownGrammarAndScriptValuesFailDuringDecoding(file: String, path: String, value: String, reason: String) throws {
        try self.withAsset(file, path: path, value: value) { directory in
            do {
                _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
                Issue.record("Accepted invalid field \(path)")
            } catch DecodingError.dataCorrupted(let context) {
                #expect(context.debugDescription == reason)
            }
        }
    }

    @Test
    func variantNeutralGoldExampleRendersEachShortTwigToken() throws {
        try self.withAsset("gold_examples", path: "0.results.0.requestedVariant", value: NSNull()) { directory in
            let service = HistoricalTranslationService(resourceDirectory: directory)
            let result = service.translate(text: "The wolf hunts at night", script: .younger, youngerVariant: .shortTwig)
            #expect(result.derivationKind == .goldExample)
            #expect(result.requestedVariant == YoungerFutharkVariant.shortTwig.rawValue)
            #expect(result.glyphOutput == "ᚢᛚᚠᚱ ᚢᛆᛁᚦᛁᚱ ᚢᛙ ᚿᚢᛐᛐ")
            #expect(result.tokenBreakdown.map(\.glyphToken).joined(separator: " ") == result.glyphOutput)
            #expect(result.attestationRefs == ["yf_ref_wolf_night"])
        }
    }

    @Test
    func elderGoldParaphraseIsAvailableOnlyAtItsDeclaredFidelity() throws {
        try self.withAsset("gold_examples", path: "0.results.1.fidelity", value: "READABLE") { directory in
            let service = HistoricalTranslationService(resourceDirectory: directory)
            let text = "The wolf hunts at night"
            let result = service.translate(text: text, script: .elder, fidelity: .readable)
            #expect(result.derivationKind == .goldExample)
            #expect(result.normalizedForm == "wulfaz waiþiþi nahts")
            #expect(result.attestationRefs == ["ef_ref_wolf_night"])
            #expect(service.translate(text: text, script: .elder, fidelity: .strict).derivationKind != .goldExample)
        }
    }

    @Test
    func readableElderParaphrasePreservesItsEvidenceLimit() throws {
        try self.withAsset("fallback_templates", path: "paraphrasesByStage.PROTO_NORSE", value: ["lupine": "WULFAZ"]) { directory in
            let service = HistoricalTranslationService(resourceDirectory: directory)
            let result = service.translate(text: "lupine", script: .elder, fidelity: .readable)
            #expect(result.normalizedForm == "wulfaz")
            #expect(result.historicalStage == .protoNorse)
            #expect(result.evidenceTier == .approximate)
            #expect(result.primaryProvenance?.detail == "Readable-mode paraphrase")
            #expect(!service.translate(text: "lupine", script: .elder).isAvailable)
        }
    }

    private func expectInvalidMetadata(in directory: URL, reason: String) throws {
        do {
            _ = try AssetTranslationDatasetProvider(resourceDirectory: directory)
            Issue.record("Accepted invalid metadata. Expected \(reason)")
        } catch let error as TranslationDatasetError {
            #expect(error.errorDescription == "Invalid translation metadata: \(reason)")
        }
    }

    private func withAsset(_ file: String, path: String, value: Any, inspect: (URL) throws -> Void) throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("TranslationCuration/source/translation")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: source, to: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(file + ".json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.mutableContainers])
        let keys = path.components(separatedBy: ".")
        var current: Any = object
        for key in keys.dropLast() {
            if let index = Int(key) {
                let rows = try #require(current as? NSMutableArray)
                try #require(index < rows.count)
                current = rows[index]
            } else {
                let fields = try #require(current as? NSMutableDictionary)
                current = try #require(fields[key])
            }
        }
        let row = try #require(current as? NSMutableDictionary)
        let field = try #require(keys.last)
        row[field] = value
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        try inspect(directory)
    }
}
