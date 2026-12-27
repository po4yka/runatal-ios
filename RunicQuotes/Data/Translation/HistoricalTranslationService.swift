//
//  HistoricalTranslationService.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import os

protocol TranslationEngine: Sendable {
    var script: RunicScript { get }
    var engineVersion: String { get }
    var datasetVersion: String { get }
    func translate(_ request: TranslationRequest) -> TranslationResult
}

private enum TranslationSourceLanguageDetector {
    static func detect(text: String, requested: TranslationSourceLanguage) -> TranslationSourceLanguage {
        guard requested == .english else { return requested }

        let unsupported = text.precomposedStringWithCanonicalMapping.unicodeScalars.contains {
            !$0.isASCII && $0 != "ʼ" && $0.properties.isAlphabetic
        }
        return unsupported ? .unsupported : .english
    }
}

/// Structured offline historical translation and Erebor transcription service.
final class HistoricalTranslationService: Sendable {
    /// Swift initializes this snapshot once, on the first lookup. Creating a service does no I/O.
    private static let bundledFactory = loadFactory(resourceDirectory: nil)

    private static func loadFactory(resourceDirectory: URL?) -> TranslationEngineFactory? {
        do {
            return try TranslationEngineFactory(provider: AssetTranslationDatasetProvider(resourceDirectory: resourceDirectory))
        } catch {
            Logger(subsystem: AppConstants.loggingSubsystem, category: "TranslationDataset").error("Historical dataset unavailable: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }

    private enum Source: Sendable {
        case bundled
        case custom(TranslationEngineFactory?)
    }

    private let source: Source

    private var engineFactory: TranslationEngineFactory? {
        switch self.source {
        case .bundled: Self.bundledFactory
        case .custom(let factory): factory
        }
    }

    init() {
        self.source = .bundled
    }

    init(
        lexiconStore: HistoricalLexiconStore,
        runicCorpusStore: RunicCorpusStore,
        ereborStore: EreborOrthographyStore,
    ) {
        self.source = .custom(TranslationEngineFactory(
            lexiconStore: lexiconStore,
            runicCorpusStore: runicCorpusStore,
            ereborStore: ereborStore,
        ))
    }

    init(resourceDirectory: URL) {
        self.source = .custom(Self.loadFactory(resourceDirectory: resourceDirectory))
    }

    var versionSignature: String {
        [
            self.engineFactory?.create(.elder).engineVersion ?? "dataset-unavailable",
            self.engineFactory?.create(.younger).engineVersion ?? "dataset-unavailable",
            self.engineFactory?.create(.cirth).engineVersion ?? "dataset-unavailable",
        ].joined(separator: "|")
    }

    func engineVersion(for script: RunicScript) -> String {
        self.engineFactory?.create(script).engineVersion ?? "dataset-unavailable"
    }

    var datasetVersion: String {
        self.engineFactory?.create(.elder).datasetVersion ?? "dataset-unavailable"
    }

    func translate(
        _ request: TranslationRequest,
    ) -> TranslationResult {
        let resolvedLanguage = TranslationSourceLanguageDetector.detect(
            text: request.sourceText,
            requested: request.sourceLanguage,
        )
        let normalizedRequest = TranslationRequest(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            youngerVariant: request.youngerVariant,
            sourceLanguage: resolvedLanguage,
            evidenceCap: request.evidenceCap,
        )

        guard resolvedLanguage.isSupported else {
            return self.unsupportedLanguageResult(for: normalizedRequest)
        }

        guard let engineFactory else {
            return self.datasetUnavailableResult(for: normalizedRequest)
        }
        let result = engineFactory.create(request.script).translate(normalizedRequest)
        if request.fidelity == .strict || request.evidenceCap == .attestedOnly, result.isAvailable {
            let unsupported = HistoricalGlyphInventory.unsupportedGlyphs(in: result, request: normalizedRequest)
            if !unsupported.isEmpty {
                return self.invalidGlyphResult(for: normalizedRequest, attempted: result, unsupported: unsupported)
            }
        }
        let isAttestedPhrase = result.resolutionStatus == .attested && result.evidenceTier == .attested && result.isAvailable
        guard request.evidenceCap != .attestedOnly || isAttestedPhrase else {
            return self.attestationUnavailableResult(for: normalizedRequest, attempted: result)
        }
        return result
    }

    func translate(
        text: String,
        script: RunicScript,
        fidelity: TranslationFidelity = .default,
        youngerVariant: YoungerFutharkVariant = .default,
        sourceLanguage: TranslationSourceLanguage = .english,
        evidenceCap: TranslationEvidenceCap = .fullDataset,
    ) -> TranslationResult {
        self.translate(
            TranslationRequest(
                sourceText: text,
                script: script,
                fidelity: fidelity,
                youngerVariant: youngerVariant,
                sourceLanguage: sourceLanguage,
                evidenceCap: evidenceCap,
            ),
        )
    }

    func translateAllAvailable(
        text: String,
        fidelity: TranslationFidelity = .default,
        youngerVariant: YoungerFutharkVariant = .default,
        sourceLanguage: TranslationSourceLanguage = .english,
        evidenceCap: TranslationEvidenceCap = .fullDataset,
    ) -> [TranslationResult] {
        RunicScript.allCases.map {
            self.translate(
                text: text,
                script: $0,
                fidelity: fidelity,
                youngerVariant: youngerVariant,
                sourceLanguage: sourceLanguage,
                evidenceCap: evidenceCap,
            )
        }
    }

    private func invalidGlyphResult(for request: TranslationRequest, attempted: TranslationResult, unsupported: [String]) -> TranslationResult {
        TranslationResult(
            sourceText: request.sourceText, script: request.script, fidelity: request.fidelity,
            derivationKind: attempted.derivationKind, historicalStage: attempted.historicalStage,
            normalizedForm: "", diplomaticForm: "", glyphOutput: "", requestedVariant: attempted.requestedVariant,
            resolutionStatus: .unavailable, supportLevel: .unsupported, evidenceTier: .unsupported, confidence: 0,
            notes: attempted.notes + ["Strict rendering rejected characters outside the selected runic inventory."],
            unresolvedTokens: unsupported, provenance: attempted.provenance,
            inputLanguage: attempted.inputLanguage,
            userFacingWarnings: attempted.userFacingWarnings + ["The historical data contains unsupported rune glyphs for the selected script."],
            engineVersion: attempted.engineVersion, datasetVersion: attempted.datasetVersion,
        )
    }

    private func datasetUnavailableResult(for request: TranslationRequest) -> TranslationResult {
        TranslationResult(
            sourceText: request.sourceText, script: request.script, fidelity: request.fidelity,
            historicalStage: .modernEnglish, normalizedForm: "", diplomaticForm: "", glyphOutput: "",
            resolutionStatus: .unavailable, notes: ["The offline historical dataset could not be loaded."],
            unresolvedTokens: [request.sourceText],
            userFacingWarnings: ["Historical data is unavailable. Modern spelling transcription remains available."],
            engineVersion: self.engineVersion(for: request.script), datasetVersion: self.datasetVersion,
        )
    }

    private func attestationUnavailableResult(for request: TranslationRequest, attempted: TranslationResult) -> TranslationResult {
        TranslationResult(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            derivationKind: attempted.derivationKind,
            historicalStage: attempted.historicalStage,
            normalizedForm: "",
            diplomaticForm: "",
            glyphOutput: "",
            requestedVariant: attempted.requestedVariant,
            resolutionStatus: .unavailable,
            confidence: 0,
            notes: ["Attested-only mode requires a cited, attested complete phrase or inscription; lexical and spelling reconstruction cannot satisfy it."],
            unresolvedTokens: request.sourceText.isEmpty ? [] : [request.sourceText],
            provenance: attempted.provenance,
            attestationRefs: [],
            inputLanguage: attempted.inputLanguage,
            userFacingWarnings: ["No exact attested phrase is available for this request."],
            engineVersion: self.engineVersion(for: request.script),
            datasetVersion: self.datasetVersion,
        )
    }

    private func unsupportedLanguageResult(for request: TranslationRequest) -> TranslationResult {
        let unsupported = request.sourceText.precomposedStringWithCanonicalMapping.filter { $0.isLetter && !$0.isASCII && $0 != "ʼ" }
        let detail = unsupported.isEmpty ? "" : " Unsupported letters: " + Array(Set(unsupported)).sorted().map(String.init).joined(separator: ", ")
        return TranslationResult(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            derivationKind: .tokenComposed,
            historicalStage: .modernEnglish,
            normalizedForm: "",
            diplomaticForm: "",
            glyphOutput: "",
            requestedVariant: request.script == .younger ? request.youngerVariant.rawValue : nil,
            resolutionStatus: .unavailable,
            supportLevel: .unsupported,
            evidenceTier: .unsupported,
            confidence: 0,
            notes: ["Historical translation currently supports English source text only."],
            unresolvedTokens: [],
            provenance: [],
            tokenBreakdown: [],
            attestationRefs: [],
            inputLanguage: .unsupported,
            userFacingWarnings: [
                "Translation supports English input only with A–Z letters." + detail,
                "Use transliteration for Latin-letter text; unsupported characters remain visible.",
            ],
            engineVersion: self.engineVersion(for: request.script),
            datasetVersion: self.datasetVersion,
        )
    }
}

private final class TranslationEngineFactory: Sendable {
    let elderEngine: any TranslationEngine
    let youngerEngine: any TranslationEngine
    let cirthEngine: any TranslationEngine

    convenience init(provider: AssetTranslationDatasetProvider) {
        self.init(lexiconStore: provider, runicCorpusStore: provider, ereborStore: provider)
    }

    init(lexiconStore: HistoricalLexiconStore, runicCorpusStore: RunicCorpusStore, ereborStore: EreborOrthographyStore) {
        let catalog = HistoricalSourceCatalog(
            sourceManifest: lexiconStore.sourceManifest(),
            corpusReferences: runicCorpusStore.runicCorpusReferences(),
        )
        let lookup = HistoricalLexiconLookup(lexiconStore: lexiconStore, sourceCatalog: catalog)
        let templates = RunicPhraseTemplateResolver(runicCorpusStore: runicCorpusStore, sourceCatalog: catalog)
        let renderer = CirthFontRenderer(tables: ereborStore.ereborTables())
        let examples = TranslationGoldExampleResolver(runicCorpusStore: runicCorpusStore, cirthRenderer: renderer)
        self.elderEngine = ElderFutharkTranslationEngine(lookup: lookup, templates: templates, examples: examples)
        self.youngerEngine = YoungerFutharkTranslationEngine(lookup: lookup, templates: templates, examples: examples)
        self.cirthEngine = EreborCirthTranslationEngine(
            runicCorpusStore: runicCorpusStore, ereborStore: ereborStore, renderer: renderer, examples: examples,
        )
    }

    func create(_ script: RunicScript) -> any TranslationEngine {
        switch script {
        case .elder:
            self.elderEngine
        case .younger:
            self.youngerEngine
        case .cirth:
            self.cirthEngine
        }
    }
}
