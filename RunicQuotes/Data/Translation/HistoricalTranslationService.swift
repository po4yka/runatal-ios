//
//  HistoricalTranslationService.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
import os

// swiftlint:disable file_length function_body_length function_parameter_count

// MARK: - Service

protocol TranslationEngine: Sendable {
    var script: RunicScript { get }
    var engineVersion: String { get }
    var datasetVersion: String { get }
    func translate(_ request: TranslationRequest) -> TranslationResult
}

private enum TranslationSourceLanguageDetector {
    static func detect(text: String, requested: TranslationSourceLanguage) -> TranslationSourceLanguage {
        guard requested == .english else { return requested }

        let letterScalars = text.unicodeScalars.filter(\.properties.isAlphabetic)
        guard !letterScalars.isEmpty else { return .english }

        let isPlainLatin = letterScalars.allSatisfy { $0.isASCII && CharacterSet.letters.contains($0) }
        return isPlainLatin ? .english : .unsupported
    }
}

/// Structured offline historical translation and Erebor transcription service.
final class HistoricalTranslationService: Sendable {
    private let assetProvider: AssetTranslationDatasetProvider?
    private let engineFactory: TranslationEngineFactory?

    init(
        lexiconStore: HistoricalLexiconStore,
        runicCorpusStore: RunicCorpusStore,
        ereborStore: EreborOrthographyStore,
    ) {
        self.assetProvider = nil
        self.engineFactory = TranslationEngineFactory(
            elderEngine: ElderFutharkTranslationEngine(
                lexiconStore: lexiconStore,
                runicCorpusStore: runicCorpusStore,
            ),
            youngerEngine: YoungerFutharkTranslationEngine(
                lexiconStore: lexiconStore,
                runicCorpusStore: runicCorpusStore,
            ),
            cirthEngine: EreborCirthTranslationEngine(
                runicCorpusStore: runicCorpusStore,
                ereborStore: ereborStore,
            ),
        )
    }

    private init(datasetProvider: AssetTranslationDatasetProvider) {
        self.assetProvider = datasetProvider
        self.engineFactory = TranslationEngineFactory(
            elderEngine: ElderFutharkTranslationEngine(
                lexiconStore: datasetProvider,
                runicCorpusStore: datasetProvider,
            ),
            youngerEngine: YoungerFutharkTranslationEngine(
                lexiconStore: datasetProvider,
                runicCorpusStore: datasetProvider,
            ),
            cirthEngine: EreborCirthTranslationEngine(
                runicCorpusStore: datasetProvider,
                ereborStore: datasetProvider,
            ),
        )
    }

    convenience init() {
        do {
            try self.init(datasetProvider: AssetTranslationDatasetProvider())
        } catch {
            self.init(datasetError: error.localizedDescription)
        }
    }

    init(resourceDirectory: URL) {
        do {
            let provider = try AssetTranslationDatasetProvider(resourceDirectory: resourceDirectory)
            self.assetProvider = provider
            self.engineFactory = TranslationEngineFactory(
                elderEngine: ElderFutharkTranslationEngine(lexiconStore: provider, runicCorpusStore: provider),
                youngerEngine: YoungerFutharkTranslationEngine(lexiconStore: provider, runicCorpusStore: provider),
                cirthEngine: EreborCirthTranslationEngine(runicCorpusStore: provider, ereborStore: provider),
            )
        } catch {
            self.assetProvider = nil
            self.engineFactory = nil
        }
    }

    private init(datasetError: String) {
        self.assetProvider = nil
        self.engineFactory = nil
        Logger(subsystem: AppConstants.loggingSubsystem, category: "TranslationDataset").error("Historical dataset unavailable: \(datasetError, privacy: .public)")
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
        TranslationResult(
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
                "Translation currently supports English input only.",
                "Use transliteration for Latin-letter text; unsupported characters remain visible.",
            ],
            engineVersion: self.engineVersion(for: request.script),
            datasetVersion: self.datasetVersion,
        )
    }
}

private struct TranslationEngineFactory: Sendable {
    let elderEngine: ElderFutharkTranslationEngine
    let youngerEngine: YoungerFutharkTranslationEngine
    let cirthEngine: EreborCirthTranslationEngine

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

// MARK: - Engines

private struct YoungerFutharkTranslationEngine: TranslationEngine {
    let script: RunicScript = .younger
    let engineVersion = "yf-translation-v19"

    private let parser = EnglishSyntaxParser()
    private let sourceCatalog: HistoricalSourceCatalog
    private let goldExampleResolver: TranslationGoldExampleResolver
    private let phraseTemplateResolver: RunicPhraseTemplateResolver
    private let lexiconLookup: HistoricalLexiconLookup
    private let phonologyStage = YoungerFutharkPhonologyStage()
    private let renderer = YoungerFutharkRenderer()
    private let evidenceSynthesizer: TranslationEvidenceSynthesizer
    let datasetVersion: String

    init(lexiconStore: HistoricalLexiconStore, runicCorpusStore: RunicCorpusStore) {
        let catalog = HistoricalSourceCatalog(
            sourceManifest: lexiconStore.sourceManifest(),
            corpusReferences: runicCorpusStore.runicCorpusReferences(),
        )
        let lookup = HistoricalLexiconLookup(lexiconStore: lexiconStore, sourceCatalog: catalog)
        self.sourceCatalog = catalog
        self.goldExampleResolver = TranslationGoldExampleResolver(runicCorpusStore: runicCorpusStore)
        self.phraseTemplateResolver = RunicPhraseTemplateResolver(
            runicCorpusStore: runicCorpusStore,
            sourceCatalog: catalog,
        )
        self.lexiconLookup = lookup
        self.evidenceSynthesizer = TranslationEvidenceSynthesizer(datasetVersion: lookup.datasetVersion())
        self.datasetVersion = lookup.datasetVersion()
    }

    func translate(_ request: TranslationRequest) -> TranslationResult {
        if let gold = goldExampleResolver.resolve(
            request: request,
            engineVersion: engineVersion,
        ) {
            return gold
        }
        if let template = phraseTemplateResolver.resolveYounger(
            request: request,
            renderer: renderer,
        ) {
            return template.withEngineVersion(self.engineVersion)
        }

        let grammarRules = self.lexiconLookup.grammarRules()
        let parsed = self.parser.parse(
            request.sourceText,
            grammarRules: grammarRules,
            recognizedTerms: self.lexiconLookup.recognizedEnglishTerms(),
            multiwordExpressions: self.lexiconLookup.multiwordExpressions(),
            recognizedVerbs: self.lexiconLookup.recognizedEnglishVerbs(),
        )
        let grammar = OldNorseSentenceGrammar(rules: grammarRules).analyze(parsed.tokens.map { token in
            OldNorseGrammarToken(
                raw: token.raw, normalized: token.normalized,
                entry: self.lexiconLookup.oldNorseFor(token.normalized, fidelity: request.fidelity, evidenceCap: request.evidenceCap),
                isWord: token.type == .word,
            )
        })
        let resolutions = parsed.tokens.enumerated().compactMap { index, token -> TranslationTokenResolution? in
            if token.type == .punctuation {
                return token.asPunctuationResolution()
            }
            if grammarRules.removableWords.contains(token.normalized) {
                return nil
            }
            return self.resolveToken(token, request: request, grammaticalForm: grammar.forms[index], grammarSupported: grammar.isSupported)
        }

        return self.evidenceSynthesizer.buildResult(
            request: request,
            resolutions: resolutions,
            evidenceRequest: TranslationEvidenceRequest(
                script: self.script,
                derivationKind: .tokenComposed,
                historicalStage: .oldNorse,
                engineVersion: self.engineVersion,
                requestedVariant: request.youngerVariant.rawValue,
                baseConfidence: youngerBaseConfidence(for: request.fidelity),
                fallbackStatus: .reconstructed,
                defaultNote: "Generated using the offline Old Norse translation pipeline.",
                analysisWarnings: parsed.warnings + grammar.warnings,
                inputLanguage: request.sourceLanguage,
            ),
        )
    }

    private func resolveToken(
        _ token: ParsedEnglishToken,
        request: TranslationRequest,
        grammaticalForm: OldNorseGrammaticalForm?,
        grammarSupported: Bool,
    ) -> TranslationTokenResolution {
        var provenance: [TranslationProvenanceEntry] = []
        var notes: [String] = []
        var resolutionStatus: TranslationResolutionStatus = .reconstructed
        var historicalStage: HistoricalStage = .oldNorse

        let normalized: String
        if let pronoun = lexiconLookup.grammarRules().pronounMap[token.normalized] {
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: "barnes_nion",
                    detail: "Barnes NION I §3.2.1: configured personal-pronoun reading",
                ),
            )
            normalized = pronoun
        } else if let grammaticalForm, lexiconLookup.grammarRules().governedPrepositions[token.normalized] != nil {
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: grammaticalForm.sourceID,
                    detail: grammaticalForm.citations.joined(separator: "; "),
                ),
            )
            normalized = grammaticalForm.form
        } else if request.fidelity != .strict, let name = lexiconLookup.resolveName(token.normalized) {
            resolutionStatus = .approximated
            notes.append("Project-authored readable name adaptation; no historical name attestation is claimed.")
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Curated name adaptation",
                ),
            )
            normalized = name
        } else if let entry = lexiconLookup.oldNorseFor(
            token.normalized,
            fidelity: request.fidelity,
            evidenceCap: request.evidenceCap,
        ) {
            resolutionStatus = entry.attestationStatus == .attested ? .attested : .reconstructed
            provenance.append(self.lexiconLookup.provenanceFor(entry: entry))
            if let grammaticalForm {
                normalized = grammaticalForm.form
                provenance.append(self.lexiconLookup.provenanceFor(sourceID: grammaticalForm.sourceID, detail: grammaticalForm.citations.joined(separator: "; ")))
                notes.append("Applied a cited finite or case-agreement form.")
            } else {
                normalized = entry.lemma
                notes.append("Lexical lemma gloss; no uncited inflection is guessed.")
            }
        } else if request.fidelity != .strict, let preposition = lexiconLookup.grammarRules().prepositionMap[token.normalized] {
            // Bare mappings have no citation. Only readable and decorative modes may use them.
            resolutionStatus = .approximated
            provenance.append(self.lexiconLookup.provenanceFor(sourceID: "internal_heuristics", detail: "Preposition mapping"))
            normalized = preposition
        } else if token.isProperNameCandidate, request.fidelity != .strict {
            resolutionStatus = .approximated
            historicalStage = .modernEnglish
            notes.append("Preserved an uncatalogued proper name phonetically.")
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Proper-name preservation fallback",
                ),
            )
            normalized = token.normalized
        } else if request.fidelity != .strict, let paraphrase = lexiconLookup.fallbackParaphrase(token.normalized, stage: .oldNorse) {
            resolutionStatus = .approximated
            notes.append("Used descriptive paraphrase for '\(token.raw)'.")
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Readable-mode paraphrase",
                ),
            )
            normalized = paraphrase
        } else if request.fidelity != .strict {
            resolutionStatus = .approximated
            historicalStage = .modernEnglish
            notes.append(
                request.fidelity == .decorative
                    ? "Decorative mode preserved '\(token.raw)' phonetically."
                    : "Readable mode preserved '\(token.raw)' phonetically.",
            )
            provenance.append(
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Phonological preservation fallback",
                ),
            )
            normalized = token.normalized
        } else {
            return TranslationTokenResolution(
                sourceToken: token.raw,
                normalizedToken: "",
                diplomaticToken: "",
                glyphToken: "",
                resolutionStatus: .unavailable,
                notes: ["Missing Old Norse lemma for '\(token.raw)'."],
                unresolvedToken: token.raw,
            )
        }

        if !grammarSupported {
            resolutionStatus = .approximated
        }
        let phonology = self.phonologyStage.rewrite(normalized)
        notes.append(contentsOf: phonology.notes)
        let diplomatic = phonology.form
        let glyph = self.renderer.render(diplomatic, variant: request.youngerVariant)

        return TranslationTokenResolution(
            sourceToken: token.raw,
            normalizedToken: normalized,
            diplomaticToken: diplomatic,
            glyphToken: glyph,
            resolutionStatus: resolutionStatus,
            notes: Array(Set(notes)),
            provenance: provenance.uniquedBy(\.stableID),
            historicalStage: historicalStage,
        )
    }
}

private struct ElderFutharkTranslationEngine: TranslationEngine {
    let script: RunicScript = .elder
    let engineVersion = "ef-translation-v14"

    private let parser = EnglishSyntaxParser()
    private let goldExampleResolver: TranslationGoldExampleResolver
    private let phraseTemplateResolver: RunicPhraseTemplateResolver
    private let lexiconLookup: HistoricalLexiconLookup
    private let lexicalStage: ProtoNorseLexicalStage
    private let renderer = ElderRuneRenderer()
    private let evidenceSynthesizer: TranslationEvidenceSynthesizer
    let datasetVersion: String

    init(lexiconStore: HistoricalLexiconStore, runicCorpusStore: RunicCorpusStore) {
        let sourceCatalog = HistoricalSourceCatalog(
            sourceManifest: lexiconStore.sourceManifest(),
            corpusReferences: runicCorpusStore.runicCorpusReferences(),
        )
        let lookup = HistoricalLexiconLookup(lexiconStore: lexiconStore, sourceCatalog: sourceCatalog)
        self.goldExampleResolver = TranslationGoldExampleResolver(runicCorpusStore: runicCorpusStore)
        self.phraseTemplateResolver = RunicPhraseTemplateResolver(
            runicCorpusStore: runicCorpusStore,
            sourceCatalog: sourceCatalog,
        )
        self.lexiconLookup = lookup
        self.lexicalStage = ProtoNorseLexicalStage(lexiconLookup: lookup)
        self.evidenceSynthesizer = TranslationEvidenceSynthesizer(datasetVersion: lookup.datasetVersion())
        self.datasetVersion = lookup.datasetVersion()
    }

    func translate(_ request: TranslationRequest) -> TranslationResult {
        if let gold = goldExampleResolver.resolve(
            request: request,
            engineVersion: engineVersion,
        ) {
            return gold
        }
        if let template = phraseTemplateResolver.resolveElder(
            request: request,
            renderer: renderer,
        ) {
            return template.withEngineVersion(self.engineVersion)
        }

        let parsed = self.parser.parse(
            request.sourceText,
            grammarRules: self.lexiconLookup.grammarRules(),
            recognizedTerms: self.lexiconLookup.recognizedEnglishTerms(),
            multiwordExpressions: self.lexiconLookup.multiwordExpressions(),
            recognizedVerbs: self.lexiconLookup.recognizedEnglishVerbs(),
        )
        if request.fidelity == .strict {
            return self.strictUnavailableResult(request, warnings: parsed.warnings)
        }

        let resolutions = parsed.tokens.map { token in
            if token.type == .punctuation {
                return token.asPunctuationResolution()
            }

            let output = self.lexicalStage.reconstruct(token: token, fidelity: request.fidelity, evidenceCap: request.evidenceCap)
            if let unresolved = output.unresolvedToken {
                return TranslationTokenResolution(
                    sourceToken: token.raw,
                    normalizedToken: "",
                    diplomaticToken: "",
                    glyphToken: "",
                    resolutionStatus: .unavailable,
                    notes: output.notes,
                    unresolvedToken: unresolved,
                )
            }

            let normalized = output.form ?? ""
            return TranslationTokenResolution(
                sourceToken: token.raw,
                normalizedToken: normalized,
                diplomaticToken: normalized,
                glyphToken: self.renderer.render(normalized),
                resolutionStatus: output.resolutionStatus,
                notes: output.notes,
                provenance: output.provenance,
                historicalStage: output.historicalStage,
            )
        }

        return self.evidenceSynthesizer.buildResult(
            request: request,
            resolutions: resolutions,
            evidenceRequest: TranslationEvidenceRequest(
                script: self.script,
                derivationKind: .tokenComposed,
                historicalStage: .protoNorse,
                engineVersion: self.engineVersion,
                baseConfidence: elderBaseConfidence(for: request.fidelity),
                fallbackStatus: .reconstructed,
                defaultNote: "Generated using the offline Proto-Norse translation pipeline.",
                analysisWarnings: parsed.warnings,
                inputLanguage: request.sourceLanguage,
            ),
        )
    }

    private func strictUnavailableResult(_ request: TranslationRequest, warnings: [String]) -> TranslationResult {
        TranslationResult(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            derivationKind: .phraseTemplate,
            historicalStage: .protoNorse,
            normalizedForm: "",
            diplomaticForm: "",
            glyphOutput: "",
            resolutionStatus: .unavailable,
            supportLevel: .unsupported,
            evidenceTier: .unsupported,
            confidence: 0,
            notes: ["Missing attested or reconstructed Elder Futhark pattern for this phrase."],
            unresolvedTokens: request.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? []
                : [request.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)],
            provenance: [],
            tokenBreakdown: [],
            attestationRefs: [],
            inputLanguage: request.sourceLanguage,
            userFacingWarnings: warnings,
            engineVersion: self.engineVersion,
            datasetVersion: self.datasetVersion,
        )
    }
}

private struct EreborCirthTranslationEngine: TranslationEngine {
    let script: RunicScript = .cirth
    let engineVersion = "cirth-translation-v12"

    private let parser = EnglishSyntaxParser()
    private let goldExampleResolver: TranslationGoldExampleResolver
    private let tokenizer: CirthOrthographyStage
    private let evidenceSynthesizer: TranslationEvidenceSynthesizer
    let datasetVersion: String

    init(runicCorpusStore: RunicCorpusStore, ereborStore: EreborOrthographyStore) {
        let sourceCatalog = HistoricalSourceCatalog(
            sourceManifest: ereborStore.sourceManifest(),
            corpusReferences: runicCorpusStore.runicCorpusReferences(),
        )
        self.goldExampleResolver = TranslationGoldExampleResolver(
            runicCorpusStore: runicCorpusStore,
            cirthRenderer: CirthFontRenderer(tables: ereborStore.ereborTables()),
        )
        self.tokenizer = CirthOrthographyStage(
            ereborStore: ereborStore,
            sourceCatalog: sourceCatalog,
        )
        self.evidenceSynthesizer = TranslationEvidenceSynthesizer(datasetVersion: ereborStore.datasetManifest().version)
        self.datasetVersion = ereborStore.datasetManifest().version
    }

    func translate(_ request: TranslationRequest) -> TranslationResult {
        if let gold = goldExampleResolver.resolve(
            request: request,
            engineVersion: engineVersion,
        ) {
            return gold
        }
        if let phrase = tokenizer.resolvePhrase(request: request) {
            return phrase.with(
                engineVersion: self.engineVersion,
                datasetVersion: self.datasetVersion,
            )
        }

        let parsed = self.parser.parse(request.sourceText)
        let resolutions = parsed.tokens.map { token in
            if token.type == .punctuation {
                return token.asPunctuationResolution()
            }

            let output = self.tokenizer.renderToken(token: token.normalized, fidelity: request.fidelity)
            if let unresolved = output.unresolvedToken {
                return TranslationTokenResolution(
                    sourceToken: token.raw,
                    normalizedToken: "",
                    diplomaticToken: "",
                    glyphToken: "",
                    resolutionStatus: .unavailable,
                    notes: output.notes,
                    unresolvedToken: unresolved,
                )
            }

            return TranslationTokenResolution(
                sourceToken: token.raw,
                normalizedToken: token.normalized,
                diplomaticToken: output.diplomatic ?? "",
                glyphToken: output.glyphs ?? "",
                resolutionStatus: output.resolutionStatus,
                notes: output.notes,
                provenance: output.provenance,
            )
        }

        return self.evidenceSynthesizer.buildResult(
            request: request,
            resolutions: resolutions,
            evidenceRequest: TranslationEvidenceRequest(
                script: self.script,
                derivationKind: .sequenceTranscription,
                historicalStage: .ereborEnglish,
                engineVersion: self.engineVersion,
                baseConfidence: cirthBaseConfidence(for: request.fidelity),
                fallbackStatus: .reconstructed,
                defaultNote: "Generated using the offline Erebor transcription pipeline.",
                analysisWarnings: parsed.warnings,
                inputLanguage: request.sourceLanguage,
            ),
        )
    }
}

// MARK: - Parsing

private struct EnglishSyntaxParser {
    func parse(_ text: String) -> ParsedEnglishText {
        self.parse(
            text,
            grammarRules: .empty,
            recognizedTerms: [],
            multiwordExpressions: [],
        )
    }

    func parse(_ text: String, lexiconLookup: HistoricalLexiconLookup) -> ParsedEnglishText {
        self.parse(
            text,
            grammarRules: lexiconLookup.grammarRules(),
            recognizedTerms: lexiconLookup.recognizedEnglishTerms(),
            multiwordExpressions: lexiconLookup.multiwordExpressions(),
            recognizedVerbs: lexiconLookup.recognizedEnglishVerbs(),
        )
    }

    func parse(
        _ text: String,
        grammarRules: GrammarRulesData,
        recognizedTerms: Set<String>,
        multiwordExpressions: [String],
        recognizedVerbs: Set<String> = [],
    ) -> ParsedEnglishText {
        let normalizedText = text
            .replacingOccurrences(of: "[’‘ʼ]", with: "'", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)

        var warnings = [String]()

        let rawTokens = self.tokenize(normalizedText)
            .flatMap { self.expandContractions(in: $0, warnings: &warnings, pronouns: Set(grammarRules.pronounMap.keys)) }
            .map { value in
                ParsedEnglishToken(
                    raw: value,
                    normalized: value.lowercased(),
                    type: value.contains(where: \.isLetter) && value.allSatisfy { $0.isLetter || $0 == "'" } ? .word : .punctuation,
                    isProperNameCandidate: value.first?.isUppercase == true,
                )
            }

        if rawTokens.contains(where: {
            $0.type == .punctuation && !$0.raw.allSatisfy(\.isNumber) && !self.punctuationCharacters.contains($0.raw)
        }) {
            warnings.append("Symbols and quotation marks are preserved literally; their meaning is not historically translated.")
        }

        let mergedTokens = self.mergeMultiwordExpressions(
            in: rawTokens,
            phrases: multiwordExpressions,
        )

        var tokens = [ParsedEnglishToken]()
        tokens.reserveCapacity(mergedTokens.count)

        for (index, token) in mergedTokens.enumerated() {
            guard token.type == .word else {
                tokens.append(token)
                continue
            }

            var normalized = token.normalized
            if let strippedPossessive = stripPossessive(normalized), strippedPossessive != normalized {
                normalized = strippedPossessive
                warnings.append("Possessive constructions are currently simplified to bare nouns.")
            }

            if let auxiliaryLemma = grammarRules.auxiliaryMap[normalized] {
                let shouldCollapseAuxiliary =
                    self.collapsibleAuxiliaries.contains(normalized) &&
                    self.hasFollowingVerb(after: index, in: mergedTokens, recognizedVerbs: recognizedVerbs)

                if shouldCollapseAuxiliary {
                    warnings.append("Auxiliary chains are simplified to the main lexical verb.")
                    continue
                }
                normalized = auxiliaryLemma
            }

            if let negationLemma = grammarRules.negationMap[normalized] {
                normalized = negationLemma
            }

            tokens.append(
                ParsedEnglishToken(
                    raw: token.raw,
                    normalized: normalized,
                    type: token.type,
                    isProperNameCandidate: token.isProperNameCandidate,
                ),
            )
        }

        let firstVerbIndex = tokens.firstIndex {
            $0.type == .word && recognizedVerbs.contains($0.normalized)
        } ?? tokens.count
        let firstPrepositionIndex = tokens.firstIndex {
            self.commonPrepositions.contains($0.normalized) || grammarRules.prepositionMap[$0.normalized] != nil
        }

        let shouldWarnAboutImperative =
            firstVerbIndex == 0 && {
                guard let firstWord = tokens.first else { return false }
                return firstWord.type == .word &&
                    !grammarRules.pronounMap.keys.contains(firstWord.normalized) &&
                    !grammarRules.removableWords.contains(firstWord.normalized)
            }()

        if shouldWarnAboutImperative {
            warnings.append("Imperative readings are handled conservatively and may stay approximate.")
        }

        if tokens.contains(where: { $0.isProperNameCandidate && !recognizedTerms.contains($0.normalized) }) {
            warnings.append("Uncurated proper names may be preserved phonetically.")
        }

        return ParsedEnglishText(
            originalText: text,
            normalizedText: normalizedText,
            tokens: tokens,
            subjectTokens: tokens.safeSlice(from: 0, to: firstVerbIndex),
            verbTokens: firstVerbIndex < tokens.count ? [tokens[firstVerbIndex]] : [],
            modifierTokens: firstPrepositionIndex.map { Array(tokens.dropFirst($0)) } ?? [],
            warnings: Array(Set(warnings)),
        )
    }

    private func expandContractions(
        in token: String,
        warnings: inout [String],
        pronouns: Set<String>,
    ) -> [String] {
        let normalized = token.lowercased()
        if self.punctuationCharacters.contains(normalized) {
            return [token]
        }

        if normalized == "won't" {
            warnings.append("Expanded an English contraction for analysis.")
            return ["will", "not"]
        }
        if normalized == "can't" {
            warnings.append("Expanded an English contraction for analysis.")
            return ["can", "not"]
        }
        if normalized.hasSuffix("n't"), normalized.count > 3 {
            warnings.append("Expanded an English contraction for analysis.")
            return [String(normalized.dropLast(3)), "not"]
        }

        guard let apostropheIndex = normalized.firstIndex(of: "'") else {
            return [token]
        }

        let prefix = String(normalized[..<apostropheIndex])
        let suffix = String(normalized[normalized.index(after: apostropheIndex)...])

        switch suffix {
        case "re":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "are"]
        case "m":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "am"]
        case "ve":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "have"]
        case "ll":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "will"]
        case "d":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "would"]
        case "s" where pronouns.contains(prefix):
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "is"]
        default:
            return [token]
        }
    }

    private func mergeMultiwordExpressions(
        in tokens: [ParsedEnglishToken],
        phrases: [String],
    ) -> [ParsedEnglishToken] {
        let phraseParts = phrases.map { $0.split(separator: " ").map(String.init) }
        var merged = [ParsedEnglishToken]()
        var index = 0

        while index < tokens.count {
            let token = tokens[index]
            guard token.type == .word else {
                merged.append(token)
                index += 1
                continue
            }

            var matchedPhrase: [String]?
            for parts in phraseParts where index + parts.count <= tokens.count {
                let slice = Array(tokens[index ..< (index + parts.count)])
                guard slice.allSatisfy({ $0.type == .word }) else { continue }
                if zip(slice.map(\.normalized), parts).allSatisfy(==) {
                    matchedPhrase = parts
                    break
                }
            }

            if let matchedPhrase {
                let rawPhrase = tokens[index ..< (index + matchedPhrase.count)].map(\.raw).joined(separator: " ")
                merged.append(
                    ParsedEnglishToken(
                        raw: rawPhrase,
                        normalized: matchedPhrase.joined(separator: " "),
                        type: .word,
                        isProperNameCandidate: false,
                    ),
                )
                index += matchedPhrase.count
            } else {
                merged.append(token)
                index += 1
            }
        }

        return merged
    }

    private func stripPossessive(_ token: String) -> String? {
        if token.hasSuffix("'s") {
            return String(token.dropLast(2))
        }
        if token.hasSuffix("s'") {
            return String(token.dropLast())
        }
        return nil
    }

    private func hasFollowingVerb(after index: Int, in tokens: [ParsedEnglishToken], recognizedVerbs: Set<String>) -> Bool {
        // A noun phrase or punctuation ends the chain. A later verb elsewhere in
        // the sentence is not evidence that this lexical verb is auxiliary.
        for token in tokens.dropFirst(index + 1) {
            guard token.type == .word else { return false }
            if ["not", "never"].contains(token.normalized) {
                continue
            }
            return recognizedVerbs.contains(token.normalized)
        }
        return false
    }

    /// Tokenize complete graphemes, retaining every non-whitespace character.
    /// Letter/number boundaries are explicit; apostrophes join only letters inside words.
    private func tokenize(_ text: String) -> [String] {
        let characters = Array(text)
        var tokens: [String] = []
        var current = ""
        var isWord: Bool?
        func flush() {
            if !current.isEmpty {
                tokens.append(current)
            }
            current = ""
            isWord = nil
        }
        for (index, character) in characters.enumerated() {
            let joinsWord = character == "'" && isWord == true && index + 1 < characters.count && characters[index + 1].isLetter
            if character.isLetter || character.isNumber {
                let nextIsWord = character.isLetter
                if let isWord, isWord != nextIsWord {
                    flush()
                }
                isWord = nextIsWord
                current.append(character)
            } else if joinsWord {
                current.append(character)
            } else {
                flush()
                if !character.isWhitespace {
                    tokens.append(String(character))
                }
            }
        }
        flush()
        return tokens
    }

    private let punctuationCharacters = Set([".", ",", "!", "?", ";", ":", "-"])
    private let collapsibleAuxiliaries = Set(["do", "does", "did", "have", "has", "had", "will", "would", "shall", "should", "can", "could", "may", "might", "must"])
    private let commonPrepositions = Set(["at", "in", "on", "under", "with", "for", "from", "to", "of"])
}

private struct ParsedEnglishText {
    let originalText: String
    let normalizedText: String
    let tokens: [ParsedEnglishToken]
    let subjectTokens: [ParsedEnglishToken]
    let verbTokens: [ParsedEnglishToken]
    let modifierTokens: [ParsedEnglishToken]
    let warnings: [String]
}

private struct ParsedEnglishToken {
    let raw: String
    let normalized: String
    let type: ParsedEnglishTokenType
    let isProperNameCandidate: Bool

    var rawLowercased: String {
        self.raw.lowercased()
    }
}

private enum ParsedEnglishTokenType {
    case word
    case punctuation
}

private extension GrammarRulesData {
    static let empty = GrammarRulesData(
        metadata: TranslationAssetMetadata(
            id: "empty-parser-grammar",
            sourceID: "internal_heuristics",
            sourceWork: "Runatal tokenizer",
            citations: ["Parsing without semantic mappings"],
            historicalStage: .modernEnglish,
            inventory: .readableParaphrase,
            licenseNote: "Project-authored parsing rules",
        ),
        removableWords: [],
        pronounFeatures: [:],
        governedPrepositions: [:],
        prepositionMap: [:],
        interrogatives: [],
        pronounMap: [:],
        auxiliaryMap: [:],
        negationMap: [:],
        multiwordExpressions: [],
        imperativeHints: [],
        englishFunctionWords: [],
    )
}

// MARK: - Shared Helpers

private struct TranslationGoldExampleResolver {
    let runicCorpusStore: RunicCorpusStore
    let cirthRenderer: CirthFontRenderer?

    init(runicCorpusStore: RunicCorpusStore, cirthRenderer: CirthFontRenderer? = nil) {
        self.runicCorpusStore = runicCorpusStore
        self.cirthRenderer = cirthRenderer
    }

    func resolve(request: TranslationRequest, engineVersion: String) -> TranslationResult? {
        guard let example = runicCorpusStore.goldExamples().first(where: {
            PhraseMatchInput($0.sourceText).key == PhraseMatchInput(request.sourceText).key
        }), let result = example.results.first(where: {
            $0.script == request.script.translationScriptName &&
                $0.fidelity == request.fidelity.rawValue &&
                (request.script != .younger || $0.requestedVariant == nil || $0.requestedVariant == request.youngerVariant.rawValue)
        }) else {
            return nil
        }

        if request.fidelity == .strict || request.evidenceCap == .attestedOnly, !result.inventory.isStrictEligible {
            return nil
        }
        let resolvedEvidenceTier = TranslationEvidenceTier(rawValue: result.evidenceTierRaw ?? "")
            ?? TranslationResult.defaultEvidenceTier(
                for: TranslationResolutionStatus(rawValue: result.resolutionStatus) ?? .unavailable,
            )
        if request.evidenceCap == .attestedOnly, resolvedEvidenceTier != .attested {
            return nil
        }

        let tokenBreakdown = result.tokenBreakdown.map { token in
            let glyphToken: String = if request.script == .cirth, let cirthRenderer {
                cirthRenderer.render(diplomatic: token.diplomaticToken)
            } else if request.script == .younger, request.youngerVariant == .shortTwig {
                YoungerFutharkRenderer().render(token.diplomaticToken, variant: .shortTwig)
            } else {
                token.glyphToken
            }

            return TranslationTokenBreakdown(
                sourceToken: token.sourceToken,
                normalizedToken: token.normalizedToken,
                diplomaticToken: token.diplomaticToken,
                glyphToken: glyphToken,
                resolutionStatus: token.resolutionStatus,
                provenance: token.provenance,
            )
        }

        let glyphOutput: String = if request.script == .cirth, let cirthRenderer {
            cirthRenderer.render(diplomatic: result.diplomaticForm)
        } else if request.script == .younger, request.youngerVariant == .shortTwig {
            YoungerFutharkRenderer().render(result.diplomaticForm, variant: .shortTwig)
        } else {
            result.glyphOutput
        }

        return TranslationResult(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            derivationKind: TranslationDerivationKind(rawValue: result.derivationKind) ?? .goldExample,
            historicalStage: HistoricalStage(rawValue: result.historicalStage) ?? .modernEnglish,
            normalizedForm: result.normalizedForm,
            diplomaticForm: result.diplomaticForm,
            glyphOutput: glyphOutput,
            requestedVariant: request.script == .younger ? request.youngerVariant.rawValue : result.requestedVariant,
            resolutionStatus: TranslationResolutionStatus(rawValue: result.resolutionStatus) ?? .unavailable,
            supportLevel: TranslationSupportLevel(rawValue: result.supportLevelRaw ?? "")
                ?? TranslationResult.defaultSupportLevel(
                    for: TranslationResolutionStatus(rawValue: result.resolutionStatus) ?? .unavailable,
                ),
            evidenceTier: resolvedEvidenceTier,
            confidence: result.confidence,
            notes: result.notes,
            unresolvedTokens: result.unresolvedTokens,
            provenance: result.provenance,
            tokenBreakdown: tokenBreakdown,
            attestationRefs: result.attestationRefs.isEmpty
                ? result.provenance.compactMap(\.referenceID).uniqued()
                : result.attestationRefs,
            inputLanguage: TranslationSourceLanguage(rawValue: result.inputLanguageRaw ?? "") ?? request.sourceLanguage,
            userFacingWarnings: result.userFacingWarnings,
            engineVersion: engineVersion,
            datasetVersion: self.runicCorpusStore.datasetManifest().version,
        ).preservingTerminalPunctuation(from: request.sourceText)
    }
}

private struct HistoricalSourceCatalog {
    private let sourceEntries: [String: TranslationSourceEntry]
    private let corpusReferences: [String: RunicCorpusReferenceEntry]

    init(sourceManifest: TranslationSourceManifest, corpusReferences: [RunicCorpusReferenceEntry] = []) {
        self.sourceEntries = Dictionary(uniqueKeysWithValues: sourceManifest.sources.map { ($0.id, $0) })
        self.corpusReferences = Dictionary(uniqueKeysWithValues: corpusReferences.map { ($0.id, $0) })
    }

    func provenanceFor(
        sourceID: String,
        referenceID: String? = nil,
        detail: String? = nil,
        sourceWork: String? = nil,
        attestationStatus: TranslationAttestationStatus? = nil,
        lemmaAuthorityID: String? = nil,
        grammaticalClass: String? = nil,
        historicalStage: String? = nil,
        licenseNote: String? = nil,
        regressionID: String? = nil,
    ) -> TranslationProvenanceEntry {
        let reference = referenceID.flatMap { self.corpusReferences[$0] }
        let source = self.sourceEntries[reference?.sourceID ?? sourceID]
            ?? self.sourceEntries["internal_heuristics"]
            ?? TranslationSourceEntry(
                id: "internal_heuristics",
                name: "Runatal heuristics",
                role: "Offline fallback logic and generated educational notes",
                work: nil,
                license: "Project-owned",
                licenseNote: nil,
                url: "https://github.com/po4yka/runatal-ios",
            )
        return TranslationProvenanceEntry(
            sourceID: source.id,
            referenceID: referenceID,
            label: reference?.label ?? source.name,
            role: source.role,
            license: source.license,
            sourceWork: sourceWork ?? reference?.sourceWork ?? source.work,
            licenseNote: licenseNote ?? reference?.licenseNote ?? source.licenseNote,
            attestationStatus: attestationStatus ?? reference?.attestationStatus,
            lemmaAuthorityID: lemmaAuthorityID,
            grammaticalClass: grammaticalClass,
            historicalStage: historicalStage ?? reference?.historicalStage,
            regressionID: regressionID ?? reference?.regressionID,
            detail: detail ?? reference?.detail,
            url: reference?.url ?? source.url,
        )
    }
}

private struct HistoricalLexiconLookup {
    private let lexiconStore: HistoricalLexiconStore
    private let sourceCatalog: HistoricalSourceCatalog
    private let oldNorseEntries: [String: OldNorseLexiconEntry]
    private let protoNorseEntries: [String: ProtoNorseLexiconEntry]

    init(lexiconStore: HistoricalLexiconStore, sourceCatalog: HistoricalSourceCatalog) {
        self.lexiconStore = lexiconStore
        self.sourceCatalog = sourceCatalog
        self.oldNorseEntries = Dictionary(
            uniqueKeysWithValues: lexiconStore.oldNorseLexicon().map { ($0.english.lowercased(), $0) },
        )
        self.protoNorseEntries = Dictionary(
            uniqueKeysWithValues: lexiconStore.protoNorseLexicon().map { ($0.english.lowercased(), $0) },
        )
    }

    func datasetVersion() -> String {
        self.lexiconStore.datasetManifest().version
    }

    func oldNorseFor(
        _ token: String,
        fidelity: TranslationFidelity,
        evidenceCap: TranslationEvidenceCap,
    ) -> OldNorseLexiconEntry? {
        let normalized = self.resolveSynonym(token)
        guard let entry = oldNorseEntries[normalized] else { return nil }
        if fidelity == .strict && (!entry.strictEligible || !entry.inventory.isStrictEligible) {
            return nil
        }
        if evidenceCap == .attestedOnly && entry.attestationStatus != .attested {
            return nil
        }
        return entry
    }

    func protoNorseFor(
        _ token: String,
        fidelity: TranslationFidelity,
        evidenceCap: TranslationEvidenceCap,
    ) -> ProtoNorseLexiconEntry? {
        let normalized = self.resolveSynonym(token)
        guard let entry = protoNorseEntries[normalized] else { return nil }
        if fidelity == .strict && (!entry.strictEligible || !entry.inventory.isStrictEligible) {
            return nil
        }
        if evidenceCap == .attestedOnly && entry.attestationStatus != .attested {
            return nil
        }
        return entry
    }

    func resolveName(_ token: String) -> String? {
        self.lexiconStore.nameAdaptations().names[token]
    }

    func fallbackParaphrase(_ token: String, stage: HistoricalStage) -> String? {
        self.lexiconStore.fallbackTemplates().paraphrasesByStage[stage.rawValue]?[token]
    }

    func fallbackSynonym(_ token: String) -> String? {
        self.lexiconStore.fallbackTemplates().synonyms[token]
    }

    func grammarRules() -> GrammarRulesData {
        self.lexiconStore.grammarRules()
    }

    func paradigmTables() -> ParadigmTablesData {
        self.lexiconStore.paradigmTables()
    }

    func provenanceFor(entry: OldNorseLexiconEntry) -> TranslationProvenanceEntry {
        self.sourceCatalog.provenanceFor(
            sourceID: entry.sourceID,
            referenceID: entry.id,
            detail: entry.citations.joined(separator: ", ").nilIfEmpty,
            sourceWork: entry.sourceWork,
            attestationStatus: entry.attestationStatus,
            lemmaAuthorityID: entry.lemmaAuthorityID,
            grammaticalClass: entry.grammaticalClass ?? entry.partOfSpeech,
            historicalStage: entry.historicalStage,
            licenseNote: entry.licenseNote,
            regressionID: entry.regressionID,
        )
    }

    func provenanceFor(entry: ProtoNorseLexiconEntry) -> TranslationProvenanceEntry {
        self.sourceCatalog.provenanceFor(
            sourceID: entry.sourceID,
            referenceID: entry.id,
            detail: entry.citations.joined(separator: ", ").nilIfEmpty,
            sourceWork: entry.sourceWork,
            attestationStatus: entry.attestationStatus,
            lemmaAuthorityID: entry.lemmaAuthorityID,
            grammaticalClass: entry.grammaticalClass ?? entry.partOfSpeech,
            historicalStage: entry.historicalStage,
            licenseNote: entry.licenseNote,
            regressionID: entry.regressionID,
        )
    }

    func provenanceFor(sourceID: String, referenceID: String? = nil, detail: String? = nil) -> TranslationProvenanceEntry {
        self.sourceCatalog.provenanceFor(sourceID: sourceID, referenceID: referenceID, detail: detail)
    }

    func multiwordExpressions() -> [String] {
        let derived = self.oldNorseEntries.keys.filter { $0.contains(" ") } + self.protoNorseEntries.keys.filter { $0.contains(" ") }
        let configured = self.lexiconStore.grammarRules().multiwordExpressions
        return Array(Set(derived + configured)).sorted {
            $0.split(separator: " ").count > $1.split(separator: " ").count
        }
    }

    func recognizedEnglishVerbs() -> Set<String> {
        let verbs = Set(self.oldNorseEntries.values.filter { $0.partOfSpeech == "verb" }.map(\.english))
        let aliases = self.lexiconStore.fallbackTemplates().synonyms.filter { verbs.contains($0.value) }.keys
        return verbs.union(aliases).union(self.lexiconStore.grammarRules().auxiliaryMap.keys)
    }

    func recognizedEnglishTerms() -> Set<String> {
        let grammarRules = self.lexiconStore.grammarRules()
        var terms = Array(oldNorseEntries.keys)
        terms.append(contentsOf: self.protoNorseEntries.keys)
        terms.append(contentsOf: self.lexiconStore.fallbackTemplates().synonyms.keys)
        terms.append(contentsOf: self.lexiconStore.fallbackTemplates().paraphrasesByStage.values.flatMap(\.keys))
        terms.append(contentsOf: self.lexiconStore.nameAdaptations().names.keys)
        terms.append(contentsOf: grammarRules.pronounMap.keys)
        terms.append(contentsOf: grammarRules.prepositionMap.keys)
        terms.append(contentsOf: grammarRules.negationMap.keys)
        terms.append(contentsOf: grammarRules.auxiliaryMap.keys)
        terms.append(contentsOf: grammarRules.removableWords)
        terms.append(contentsOf: grammarRules.interrogatives)
        terms.append(contentsOf: grammarRules.multiwordExpressions)
        terms.append(contentsOf: grammarRules.englishFunctionWords)
        return Set(terms)
    }

    private func resolveSynonym(_ token: String) -> String {
        self.lexiconStore.fallbackTemplates().synonyms[token] ?? token
    }
}

private struct RunicPhraseTemplateResolver {
    let runicCorpusStore: RunicCorpusStore
    let sourceCatalog: HistoricalSourceCatalog

    func resolveYounger(
        request: TranslationRequest,
        renderer: YoungerFutharkRenderer,
    ) -> TranslationResult? {
        guard let template = findTemplate(request: request, templates: runicCorpusStore.youngerPhraseTemplates()) else {
            return nil
        }
        return self.toTranslationResult(
            template: template,
            request: request,
            script: .younger,
            datasetVersion: self.runicCorpusStore.datasetManifest().version,
            engineVersion: "yf-template-v4",
        ) { renderer.render($0, variant: request.youngerVariant) }
    }

    func resolveElder(
        request: TranslationRequest,
        renderer: ElderRuneRenderer,
    ) -> TranslationResult? {
        guard let template = findTemplate(request: request, templates: runicCorpusStore.elderAttestedForms()) else {
            return nil
        }
        return self.toTranslationResult(
            template: template,
            request: request,
            script: .elder,
            datasetVersion: self.runicCorpusStore.datasetManifest().version,
            engineVersion: "ef-template-v4",
        ) { renderer.render($0) }
    }

    private func findTemplate(
        request: TranslationRequest,
        templates: [HistoricalPhraseTemplateEntry],
    ) -> HistoricalPhraseTemplateEntry? {
        let candidates = templates.filter {
            $0.script == request.script.translationScriptName &&
                PhraseMatchInput($0.sourceText).key == PhraseMatchInput(request.sourceText).key
        }
        let eligibleCandidates = candidates.filter {
            (request.fidelity != .strict && request.evidenceCap != .attestedOnly || $0.inventory.isStrictEligible)
                && (request.evidenceCap != .attestedOnly || $0.attestationStatus == .attested)
        }
        return eligibleCandidates.first(where: { $0.fidelity == request.fidelity.rawValue }) ??
            eligibleCandidates.first(where: { $0.fidelity == TranslationFidelity.strict.rawValue })
    }

    private func toTranslationResult(
        template: HistoricalPhraseTemplateEntry,
        request: TranslationRequest,
        script: RunicScript,
        datasetVersion: String,
        engineVersion: String,
        glyphRenderer: (String) -> String,
    ) -> TranslationResult {
        let referencesByID = Dictionary(
            uniqueKeysWithValues: runicCorpusStore.runicCorpusReferences().map { ($0.id, $0) },
        )
        let provenance = template.referenceIDs.map { referenceID in
            let sourceID = referencesByID[referenceID]?.sourceID ?? "internal_heuristics"
            return self.sourceCatalog.provenanceFor(
                sourceID: sourceID,
                referenceID: referenceID,
                sourceWork: template.sourceWork,
                attestationStatus: template.attestationStatus,
                historicalStage: template.historicalStage,
                licenseNote: template.licenseNote,
                regressionID: template.regressionID,
            )
        }
        let breakdown = template.tokenBreakdown.map { token in
            let tokenProvenance = token.referenceIDs.map { referenceID in
                let sourceID = referencesByID[referenceID]?.sourceID ?? "internal_heuristics"
                return self.sourceCatalog.provenanceFor(sourceID: sourceID, referenceID: referenceID)
            }
            return TranslationTokenBreakdown(
                sourceToken: token.sourceToken,
                normalizedToken: token.normalizedToken,
                diplomaticToken: token.diplomaticToken,
                glyphToken: glyphRenderer(token.diplomaticToken),
                resolutionStatus: TranslationResolutionStatus(rawValue: token.resolutionStatus) ?? .unavailable,
                provenance: tokenProvenance,
            )
        }
        let diplomaticTokens = breakdown.map(\.diplomaticToken)
        return TranslationResult(
            sourceText: request.sourceText,
            script: script,
            fidelity: request.fidelity,
            derivationKind: TranslationDerivationKind(rawValue: template.derivationKind) ?? .phraseTemplate,
            historicalStage: HistoricalStage(rawValue: template.historicalStage) ?? .modernEnglish,
            normalizedForm: template.normalizedForm,
            diplomaticForm: template.diplomaticForm,
            glyphOutput: stitchTokens(diplomaticTokens.map(glyphRenderer)),
            requestedVariant: script == .younger ? request.youngerVariant.rawValue : nil,
            resolutionStatus: TranslationResolutionStatus(rawValue: template.resolutionStatus) ?? .unavailable,
            supportLevel: (TranslationResolutionStatus(rawValue: template.resolutionStatus) ?? .unavailable) == .approximated
                ? .partial
                : .supported,
            evidenceTier: TranslationEvidenceTier(
                rawValue: template.attestationStatus == .attested ? TranslationEvidenceTier.attested.rawValue : TranslationEvidenceTier.reconstructed.rawValue,
            ) ?? .reconstructed,
            confidence: confidenceFor(
                status: TranslationResolutionStatus(rawValue: template.resolutionStatus) ?? .unavailable,
            ),
            notes: template.notes,
            unresolvedTokens: [],
            provenance: provenance,
            tokenBreakdown: breakdown,
            attestationRefs: template.referenceIDs,
            inputLanguage: request.sourceLanguage,
            engineVersion: engineVersion,
            datasetVersion: datasetVersion,
        ).preservingTerminalPunctuation(from: request.sourceText)
    }
}

private struct TranslationTokenResolution {
    let sourceToken: String
    let normalizedToken: String
    let diplomaticToken: String
    let glyphToken: String
    let resolutionStatus: TranslationResolutionStatus
    let notes: [String]
    let unresolvedToken: String?
    let provenance: [TranslationProvenanceEntry]
    let historicalStage: HistoricalStage?

    init(
        sourceToken: String,
        normalizedToken: String,
        diplomaticToken: String,
        glyphToken: String,
        resolutionStatus: TranslationResolutionStatus,
        notes: [String] = [],
        unresolvedToken: String? = nil,
        provenance: [TranslationProvenanceEntry] = [],
        historicalStage: HistoricalStage? = nil,
    ) {
        self.sourceToken = sourceToken
        self.normalizedToken = normalizedToken
        self.diplomaticToken = diplomaticToken
        self.glyphToken = glyphToken
        self.resolutionStatus = resolutionStatus
        self.notes = notes
        self.unresolvedToken = unresolvedToken
        self.provenance = provenance
        self.historicalStage = historicalStage
    }
}

private struct PhonologyStageOutput {
    let form: String
    let notes: [String]
}

private struct YoungerFutharkPhonologyStage {
    func rewrite(_ text: String) -> PhonologyStageOutput {
        var current = text.precomposedStringWithCanonicalMapping.lowercased()
            .replacingOccurrences(of: "[áàâäā]", with: "a", options: .regularExpression)
            .replacingOccurrences(of: "[íìîïī]", with: "i", options: .regularExpression)
            .replacingOccurrences(of: "[úùûüū]", with: "u", options: .regularExpression)
            .replacingOccurrences(of: "[ýÿœ]", with: "u", options: .regularExpression)
        var notes: [String] = []

        current = self.applyLiteralRule(
            value: current,
            target: "ei",
            replacement: "ai",
            notes: &notes,
            note: "Preserved diphthong spelling before single-vowel reduction (RuneS Sö 254: stain, aystain).",
        )
        current = self.applyLiteralRule(
            value: current,
            target: "ey",
            replacement: "au",
            notes: &notes,
            note: "Preserved diphthong spelling before single-vowel reduction (RuneS Sö 254: stain, aystain).",
        )
        current = self.applyRegexRule(
            value: current,
            pattern: #"[eéæ]"#,
            replacement: "i",
            notes: &notes,
            note: "Applied front-vowel reduction group.",
        )
        current = self.applyLiteralRule(
            value: current,
            target: "ja",
            replacement: "ia",
            notes: &notes,
            note: "Normalized glide-plus-vowel spelling for Younger Futhark.",
        )
        current = self.applyRegexRule(
            value: current,
            pattern: #"[oóǫøy]"#,
            replacement: "u",
            notes: &notes,
            note: "Applied rounded-vowel reduction group.",
        )
        current = self.applyLiteralRule(
            value: current,
            target: "g",
            replacement: "k",
            notes: &notes,
            note: "Applied voicing-neutralization group.",
        )
        current = self.applyLiteralRule(
            value: current,
            target: "d",
            replacement: "t",
            notes: &notes,
            note: "Applied devoicing group.",
        )
        current = self.applyLiteralRule(
            value: current,
            target: "ð",
            replacement: "þ",
            notes: &notes,
            note: "Normalized eth to thorn.",
        )
        for (target, replacement) in [("ll", "l"), ("nn", "n"), ("mm", "m"), ("rr", "r")] {
            current = self.applyLiteralRule(
                value: current,
                target: target,
                replacement: replacement,
                notes: &notes,
                note: "Applied geminate-simplification group.",
            )
        }

        return PhonologyStageOutput(form: current, notes: Array(Set(notes)))
    }

    private func applyRegexRule(
        value: String,
        pattern: String,
        replacement: String,
        notes: inout [String],
        note: String,
    ) -> String {
        let replaced = value.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        if replaced != value {
            notes.append(note)
        }
        return replaced
    }

    private func applyLiteralRule(
        value: String,
        target: String,
        replacement: String,
        notes: inout [String],
        note: String,
    ) -> String {
        let replaced = value.replacingOccurrences(of: target, with: replacement)
        if replaced != value {
            notes.append(note)
        }
        return replaced
    }
}

private struct YoungerFutharkRenderer {
    private let longBranchMap: [Character: Character] = [
        "f": "ᚠ", "u": "ᚢ", "v": "ᚢ", "w": "ᚢ", "þ": "ᚦ",
        "a": "ᛅ", "ą": "ᚬ", "r": "ᚱ", "ʀ": "ᛦ", "k": "ᚴ",
        "g": "ᚴ", "h": "ᚼ", "n": "ᚾ", "i": "ᛁ", "j": "ᛁ",
        "s": "ᛋ", "t": "ᛏ", "d": "ᛏ", "b": "ᛒ", "p": "ᛒ",
        "m": "ᛘ", "l": "ᛚ", " ": " ",
    ]

    private let shortTwigMap: [Character: Character] = [
        "f": "ᚠ", "u": "ᚢ", "v": "ᚢ", "w": "ᚢ", "þ": "ᚦ",
        "a": "ᛆ", "ą": "ᚭ", "r": "ᚱ", "ʀ": "ᛧ", "k": "ᚴ",
        "g": "ᚴ", "h": "ᚽ", "n": "ᚿ", "i": "ᛁ", "j": "ᛁ",
        "s": "ᛌ", "t": "ᛐ", "d": "ᛐ", "b": "ᛓ", "p": "ᛓ",
        "m": "ᛙ", "l": "ᛚ", " ": " ",
    ]

    func render(_ text: String, variant: YoungerFutharkVariant) -> String {
        let map = variant == .longBranch ? self.longBranchMap : self.shortTwigMap
        return String(text.map { map[$0] ?? $0 })
    }
}

private struct ProtoNorseStageOutput {
    let form: String?
    let historicalStage: HistoricalStage
    let notes: [String]
    let resolutionStatus: TranslationResolutionStatus
    let unresolvedToken: String?
    let provenance: [TranslationProvenanceEntry]
}

private struct ProtoNorseLexicalStage {
    let lexiconLookup: HistoricalLexiconLookup

    func reconstruct(
        token: ParsedEnglishToken,
        fidelity: TranslationFidelity,
        evidenceCap: TranslationEvidenceCap,
    ) -> ProtoNorseStageOutput {
        let entry = self.lexiconLookup.protoNorseFor(
            token.normalized,
            fidelity: fidelity,
            evidenceCap: evidenceCap,
        )
        let paraphrase = self.lexiconLookup.fallbackParaphrase(token.normalized, stage: .protoNorse)

        if let entry {
            return ProtoNorseStageOutput(
                form: entry.form,
                historicalStage: .protoNorse,
                notes: [],
                resolutionStatus: entry.attestationStatus == .attested
                    ? .attested
                    : (entry.strictEligible ? .reconstructed : .approximated),
                unresolvedToken: nil,
                provenance: [self.lexiconLookup.provenanceFor(entry: entry)],
            )
        }

        if fidelity == .strict {
            return ProtoNorseStageOutput(
                form: nil,
                historicalStage: .protoNorse,
                notes: ["Missing attested or reconstructed Elder Futhark pattern for '\(token.raw)'."],
                resolutionStatus: .unavailable,
                unresolvedToken: token.raw,
                provenance: [],
            )
        }

        if let paraphrase {
            return ProtoNorseStageOutput(
                form: paraphrase.lowercased(),
                historicalStage: .protoNorse,
                notes: ["Used descriptive paraphrase for '\(token.raw)'."],
                resolutionStatus: .approximated,
                unresolvedToken: nil,
                provenance: [
                    self.lexiconLookup.provenanceFor(
                        sourceID: "internal_heuristics",
                        detail: "Readable-mode paraphrase",
                    ),
                ],
            )
        }

        if token.isProperNameCandidate {
            return ProtoNorseStageOutput(
                form: token.normalized,
                historicalStage: .modernEnglish,
                notes: ["Preserved an uncatalogued proper name phonetically."],
                resolutionStatus: .approximated,
                unresolvedToken: nil,
                provenance: [
                    self.lexiconLookup.provenanceFor(
                        sourceID: "internal_heuristics",
                        detail: "Proper-name preservation fallback",
                    ),
                ],
            )
        }

        return ProtoNorseStageOutput(
            form: token.normalized,
            historicalStage: .modernEnglish,
            notes: ["Used phonological preservation for '\(token.raw)'."],
            resolutionStatus: .approximated,
            unresolvedToken: nil,
            provenance: [
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Modern English spelling fallback; meaning not translated",
                ),
            ],
        )
    }
}

private struct CirthOrthographyOutput {
    let diplomatic: String?
    let glyphs: String?
    let notes: [String]
    let resolutionStatus: TranslationResolutionStatus
    let unresolvedToken: String?
    let provenance: [TranslationProvenanceEntry]
}

private struct CirthOrthographyStage {
    let ereborStore: EreborOrthographyStore
    let sourceCatalog: HistoricalSourceCatalog
    let renderer: CirthFontRenderer

    init(ereborStore: EreborOrthographyStore, sourceCatalog: HistoricalSourceCatalog) {
        self.ereborStore = ereborStore
        self.sourceCatalog = sourceCatalog
        self.renderer = CirthFontRenderer(tables: ereborStore.ereborTables())
    }

    func resolvePhrase(request: TranslationRequest) -> TranslationResult? {
        guard let mapping = ereborStore.ereborTables().phraseMappings.first(where: {
            PhraseMatchInput($0.sourceText).key == PhraseMatchInput(request.sourceText).key
        }) else {
            return nil
        }

        let status = TranslationResolutionStatus(rawValue: mapping.resolutionStatus) ?? .unavailable
        if request.evidenceCap == .attestedOnly, status != .attested {
            return nil
        }

        return TranslationResult(
            sourceText: request.sourceText,
            script: .cirth,
            fidelity: request.fidelity,
            derivationKind: .phraseTemplate,
            historicalStage: .ereborEnglish,
            normalizedForm: request.sourceText.lowercased(),
            diplomaticForm: mapping.diplomaticForm,
            glyphOutput: self.renderer.render(diplomatic: mapping.diplomaticForm),
            resolutionStatus: status,
            supportLevel: status == .approximated ? .partial : .supported,
            evidenceTier: TranslationResult.defaultEvidenceTier(for: status),
            confidence: confidenceFor(status: status),
            notes: mapping.notes,
            unresolvedTokens: [],
            provenance: mapping.referenceIDs.map {
                self.sourceCatalog.provenanceFor(
                    sourceID: "tolkien_appendix_e",
                    referenceID: $0,
                )
            },
            tokenBreakdown: [],
            attestationRefs: mapping.referenceIDs,
            inputLanguage: request.sourceLanguage,
            engineVersion: "cirth-phrase-v4",
            datasetVersion: self.ereborStore.datasetManifest().version,
        ).preservingTerminalPunctuation(from: request.sourceText)
    }

    func renderToken(token: String, fidelity: TranslationFidelity) -> CirthOrthographyOutput {
        let tables = self.ereborStore.ereborTables()
        let sequenceMappings = tables.longConsonants.merging(tables.longVowels) { current, _ in current }
            .merging(tables.sequences) { current, _ in current }
        let allSequences = sequenceMappings.keys.sorted { $0.count > $1.count }
        var diplomaticTokens: [String] = []
        var remaining = token.lowercased()
        var appliedCanonicalRule = false
        var approximated = false

        while !remaining.isEmpty {
            let sequence = allSequences.first { remaining.hasPrefix($0) }
            guard let firstCharacter = remaining.first else {
                break
            }
            let singleCharacter = String(firstCharacter)

            if let sequence {
                appliedCanonicalRule = true
                diplomaticTokens.append(sequence)
                remaining.removeFirst(sequence.count)
                continue
            }

            if tables.singleCharacters[singleCharacter] != nil {
                diplomaticTokens.append(singleCharacter)
                remaining.removeFirst()
                continue
            }

            if fidelity == .strict {
                return CirthOrthographyOutput(
                    diplomatic: nil,
                    glyphs: nil,
                    notes: ["Unsupported Erebor sequence in '\(token)'."],
                    resolutionStatus: .unavailable,
                    unresolvedToken: token,
                    provenance: [],
                )
            }

            diplomaticTokens.append(singleCharacter)
            remaining.removeFirst()
            approximated = true
        }

        let diplomatic = diplomaticTokens.joined(separator: tables.wordSeparator)
        return CirthOrthographyOutput(
            diplomatic: diplomatic,
            glyphs: self.renderer.render(diplomatic: diplomatic),
            notes: [
                appliedCanonicalRule ? "Applied Erebor sequence-table transcription." : nil,
                approximated ? "Used readable-mode character fallback for an unsupported Erebor sequence." : nil,
            ].compactMap { $0 },
            resolutionStatus: approximated ? .approximated : .reconstructed,
            unresolvedToken: nil,
            provenance: [
                self.sourceCatalog.provenanceFor(
                    sourceID: "tolkien_appendix_e",
                    detail: "Erebor orthography table",
                ),
            ],
        )
    }
}

private struct CirthFontRenderer {
    let tables: EreborTablesData

    func render(diplomatic: String) -> String {
        let mappings = self.tables.singleCharacters
            .merging(self.tables.sequences) { _, sequence in sequence }
            .merging(self.tables.longVowels) { _, vowel in vowel }
            .merging(self.tables.longConsonants) { _, consonant in consonant }
        return diplomatic.components(separatedBy: " ").map { word in
            word.components(separatedBy: self.tables.wordSeparator).map { mappings[$0] ?? $0 }.joined()
        }.joined(separator: " ")
    }
}

private struct ElderRuneRenderer {
    func render(_ text: String) -> String {
        RunicTransliterator.transliterate(text, to: .elder).glyphOutput
    }
}

private struct TranslationEvidenceRequest {
    let script: RunicScript
    let derivationKind: TranslationDerivationKind
    let historicalStage: HistoricalStage
    let engineVersion: String
    let requestedVariant: String?
    let baseConfidence: Double
    let fallbackStatus: TranslationResolutionStatus
    let defaultNote: String
    let analysisWarnings: [String]
    let inputLanguage: TranslationSourceLanguage

    init(
        script: RunicScript,
        derivationKind: TranslationDerivationKind,
        historicalStage: HistoricalStage,
        engineVersion: String,
        requestedVariant: String? = nil,
        baseConfidence: Double,
        fallbackStatus: TranslationResolutionStatus,
        defaultNote: String,
        analysisWarnings: [String] = [],
        inputLanguage: TranslationSourceLanguage = .english,
    ) {
        self.script = script
        self.derivationKind = derivationKind
        self.historicalStage = historicalStage
        self.engineVersion = engineVersion
        self.requestedVariant = requestedVariant
        self.baseConfidence = baseConfidence
        self.fallbackStatus = fallbackStatus
        self.defaultNote = defaultNote
        self.analysisWarnings = analysisWarnings
        self.inputLanguage = inputLanguage
    }
}

private struct TranslationEvidenceSynthesizer {
    let datasetVersion: String

    /// This path composes words at runtime. Curated complete phrases have their own references.
    private func hasCitedWords(_ resolutions: [TranslationTokenResolution]) -> Bool {
        let words = resolutions.filter { $0.sourceToken.contains(where: \.isLetter) }
        return !words.isEmpty && words.allSatisfy { word in
            word.provenance.contains { source in
                source.sourceID != "internal_heuristics" && !(source.detail ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    func buildResult(
        request: TranslationRequest,
        resolutions: [TranslationTokenResolution],
        evidenceRequest: TranslationEvidenceRequest,
    ) -> TranslationResult {
        let unresolvedTokens = Array(Set(resolutions.compactMap(\.unresolvedToken)))
        let provenance = resolutions.flatMap(\.provenance).uniquedBy(\.stableID)
        let notes = Array(Set(resolutions.flatMap(\.notes)))
        let attestationRefs = provenance.compactMap(\.referenceID).uniqued()

        let resolutionStatus: TranslationResolutionStatus = if !unresolvedTokens.isEmpty {
            .unavailable
        } else if resolutions.contains(where: { $0.resolutionStatus == .approximated }) {
            .approximated
        } else {
            evidenceRequest.fallbackStatus
        }

        let available = resolutions.filter { $0.unresolvedToken == nil }
        let normalizedForm = resolutionStatus == .unavailable ? "" : stitchTokens(available.map(\.normalizedToken))
        let diplomaticForm = resolutionStatus == .unavailable ? "" : stitchTokens(available.map(\.diplomaticToken))
        let glyphOutput = resolutionStatus == .unavailable ? "" : stitchTokens(available.map(\.glyphToken))
        let stages = Set(available.compactMap(\.historicalStage))
        let historicalStage: HistoricalStage = stages.count > 1 ? .mixed : (stages.first ?? evidenceRequest.historicalStage)
        let stageWarnings = historicalStage == .modernEnglish || historicalStage == .mixed
            ? ["Modern English spelling is preserved for some words; their meaning has not been translated into a historical language."] : []
        let userFacingWarnings = Array(Set(evidenceRequest.analysisWarnings + stageWarnings))

        if request.fidelity == .strict, resolutionStatus != .unavailable, !self.hasCitedWords(available) {
            return TranslationResult(
                sourceText: request.sourceText,
                script: evidenceRequest.script,
                fidelity: request.fidelity,
                derivationKind: evidenceRequest.derivationKind,
                historicalStage: historicalStage,
                normalizedForm: "",
                diplomaticForm: "",
                glyphOutput: "",
                requestedVariant: evidenceRequest.requestedVariant,
                resolutionStatus: .unavailable,
                supportLevel: .unsupported,
                evidenceTier: .unsupported,
                confidence: 0,
                notes: ["Strict mode requires a citation for each translated word."],
                unresolvedTokens: unresolvedTokens.isEmpty ? [request.sourceText] : unresolvedTokens,
                provenance: [],
                tokenBreakdown: [],
                attestationRefs: [],
                inputLanguage: evidenceRequest.inputLanguage,
                userFacingWarnings: userFacingWarnings + ["Strict mode requires cited evidence for visible output."],
                engineVersion: evidenceRequest.engineVersion,
                datasetVersion: self.datasetVersion,
            )
        }

        let evidenceTier = TranslationResult.defaultEvidenceTier(for: resolutionStatus)
        let supportLevel: TranslationSupportLevel = if resolutionStatus == .unavailable {
            .unsupported
        } else if evidenceTier == .approximate || !userFacingWarnings.isEmpty {
            .partial
        } else {
            .supported
        }

        return TranslationResult(
            sourceText: request.sourceText,
            script: evidenceRequest.script,
            fidelity: request.fidelity,
            derivationKind: evidenceRequest.derivationKind,
            historicalStage: historicalStage,
            normalizedForm: normalizedForm,
            diplomaticForm: diplomaticForm,
            glyphOutput: glyphOutput,
            requestedVariant: evidenceRequest.requestedVariant,
            resolutionStatus: resolutionStatus,
            supportLevel: supportLevel,
            evidenceTier: evidenceTier,
            confidence: confidenceFor(status: resolutionStatus, baseConfidence: evidenceRequest.baseConfidence),
            notes: notes.isEmpty ? [evidenceRequest.defaultNote] : notes,
            unresolvedTokens: unresolvedTokens,
            provenance: provenance,
            tokenBreakdown: available.map {
                TranslationTokenBreakdown(
                    sourceToken: $0.sourceToken,
                    normalizedToken: $0.normalizedToken,
                    diplomaticToken: $0.diplomaticToken,
                    glyphToken: $0.glyphToken,
                    resolutionStatus: $0.resolutionStatus,
                    provenance: $0.provenance,
                )
            },
            attestationRefs: attestationRefs,
            inputLanguage: evidenceRequest.inputLanguage,
            userFacingWarnings: userFacingWarnings,
            engineVersion: evidenceRequest.engineVersion,
            datasetVersion: self.datasetVersion,
        )
    }
}

// MARK: - Utilities

private extension ParsedEnglishToken {
    func asPunctuationResolution() -> TranslationTokenResolution {
        TranslationTokenResolution(
            sourceToken: self.raw,
            normalizedToken: self.raw,
            diplomaticToken: self.raw,
            glyphToken: self.raw,
            resolutionStatus: .reconstructed,
        )
    }

}

private extension Array {
    func safeSlice(from startIndex: Int, to endExclusive: Int) -> [Element] {
        guard !isEmpty, startIndex < count, startIndex < endExclusive else { return [] }
        return Array(self[Swift.max(0, startIndex) ..< Swift.min(count, endExclusive)])
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private extension TranslationProvenanceEntry {
    var stableID: String {
        [sourceID, referenceID ?? "", role, detail ?? "", label].joined(separator: "|")
    }
}

private extension TranslationResult {
    func withEngineVersion(_ engineVersion: String) -> TranslationResult {
        TranslationResult(
            sourceText: sourceText,
            script: script,
            fidelity: fidelity,
            derivationKind: derivationKind,
            historicalStage: historicalStage,
            normalizedForm: normalizedForm,
            diplomaticForm: diplomaticForm,
            glyphOutput: glyphOutput,
            requestedVariant: requestedVariant,
            resolutionStatus: resolutionStatus,
            supportLevel: supportLevel,
            evidenceTier: evidenceTier,
            confidence: confidence,
            notes: notes,
            unresolvedTokens: unresolvedTokens,
            provenance: provenance,
            tokenBreakdown: tokenBreakdown,
            attestationRefs: attestationRefs,
            inputLanguage: inputLanguage,
            userFacingWarnings: userFacingWarnings,
            engineVersion: engineVersion,
            datasetVersion: datasetVersion,
            createdAt: createdAt,
            updatedAt: updatedAt,
        )
    }

    func with(engineVersion: String, datasetVersion: String) -> TranslationResult {
        TranslationResult(
            sourceText: sourceText,
            script: script,
            fidelity: fidelity,
            derivationKind: derivationKind,
            historicalStage: historicalStage,
            normalizedForm: normalizedForm,
            diplomaticForm: diplomaticForm,
            glyphOutput: glyphOutput,
            requestedVariant: requestedVariant,
            resolutionStatus: resolutionStatus,
            supportLevel: supportLevel,
            evidenceTier: evidenceTier,
            confidence: confidence,
            notes: notes,
            unresolvedTokens: unresolvedTokens,
            provenance: provenance,
            tokenBreakdown: tokenBreakdown,
            attestationRefs: attestationRefs,
            inputLanguage: inputLanguage,
            userFacingWarnings: userFacingWarnings,
            engineVersion: engineVersion,
            datasetVersion: datasetVersion,
            createdAt: createdAt,
            updatedAt: Date(),
        )
    }
}

private extension [TranslationProvenanceEntry] {
    func uniquedBy<T: Hashable>(_ keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

private func confidenceFor(
    status: TranslationResolutionStatus,
    baseConfidence: Double = 0.9,
) -> Double {
    switch status {
    case .attested:
        0.98
    case .reconstructed:
        baseConfidence
    case .approximated:
        max(baseConfidence - 0.18, 0.3)
    case .unavailable:
        0
    }
}

private func youngerBaseConfidence(for fidelity: TranslationFidelity) -> Double {
    switch fidelity {
    case .strict:
        0.9
    case .readable:
        0.82
    case .decorative:
        0.7
    }
}

private func elderBaseConfidence(for fidelity: TranslationFidelity) -> Double {
    switch fidelity {
    case .strict:
        0.84
    case .readable:
        0.74
    case .decorative:
        0.6
    }
}

private func cirthBaseConfidence(for fidelity: TranslationFidelity) -> Double {
    switch fidelity {
    case .strict:
        0.72
    case .readable:
        0.6
    case .decorative:
        0.54
    }
}

private func stitchTokens(_ tokens: [String]) -> String {
    let punctuation = Set([".", ",", "!", "?", ";", ":"])
    var result = ""
    for (index, token) in tokens.enumerated() {
        if index > 0, !punctuation.contains(token), let previous = result.last, previous != " ", previous != "\n", previous != "-", previous != "·" {
            result.append(" ")
        }
        result.append(token)
    }
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

// swiftlint:enable file_length function_body_length function_parameter_count
