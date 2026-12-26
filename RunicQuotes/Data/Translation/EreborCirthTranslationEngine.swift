//
//  EreborCirthTranslationEngine.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct EreborCirthTranslationEngine: TranslationEngine {
    let script: RunicScript = .cirth
    let engineVersion = "cirth-translation-v12"

    private let parser = EnglishSyntaxParser()
    private let goldExampleResolver: TranslationGoldExampleResolver
    private let tokenizer: CirthOrthographyStage
    private let evidenceSynthesizer: TranslationEvidenceSynthesizer
    let datasetVersion: String

    init(runicCorpusStore: RunicCorpusStore, ereborStore: EreborOrthographyStore, renderer: CirthFontRenderer, examples: TranslationGoldExampleResolver) {
        let sourceCatalog = HistoricalSourceCatalog(
            sourceManifest: ereborStore.sourceManifest(),
            corpusReferences: runicCorpusStore.runicCorpusReferences(),
        )
        self.goldExampleResolver = examples
        self.tokenizer = CirthOrthographyStage(
            ereborStore: ereborStore,
            sourceCatalog: sourceCatalog,
            renderer: renderer,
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

private struct CirthOrthographyOutput {
    let diplomatic: String?
    let glyphs: String?
    let notes: [String]
    let resolutionStatus: TranslationResolutionStatus
    let unresolvedToken: String?
    let provenance: [TranslationProvenanceEntry]
}

private struct CirthOrthographyStage {
    let sourceCatalog: HistoricalSourceCatalog
    let renderer: CirthFontRenderer
    private let datasetVersion: String
    private let phrases: [String: EreborPhraseMappingEntry]
    private let sequences: [Character: [String]]

    init(ereborStore: EreborOrthographyStore, sourceCatalog: HistoricalSourceCatalog, renderer: CirthFontRenderer) {
        self.sourceCatalog = sourceCatalog
        self.renderer = renderer
        self.datasetVersion = ereborStore.datasetManifest().version
        let tables = renderer.tables
        self.phrases = Dictionary(tables.phraseMappings.map { (PhraseMatchInput($0.sourceText).key, $0) }, uniquingKeysWith: { first, _ in first })
        let keys = Set(tables.longConsonants.keys).union(tables.longVowels.keys).union(tables.sequences.keys)
        var sequences: [Character: [String]] = [:]
        for sequence in keys.sorted(by: { $0.count > $1.count }) {
            if let initial = sequence.first {
                sequences[initial, default: []].append(sequence)
            }
        }
        self.sequences = sequences
    }

    func resolvePhrase(request: TranslationRequest) -> TranslationResult? {
        guard let mapping = self.phrases[PhraseMatchInput(request.sourceText).key] else {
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
            datasetVersion: self.datasetVersion,
        ).preservingTerminalPunctuation(from: request.sourceText)
    }

    func renderToken(token: String, fidelity: TranslationFidelity) -> CirthOrthographyOutput {
        let tables = self.renderer.tables
        var diplomaticTokens: [String] = []
        var remaining = token.lowercased()[...]
        var appliedCanonicalRule = false
        var approximated = false

        while let firstCharacter = remaining.first {
            if let sequence = self.sequences[firstCharacter]?.first(where: { remaining.hasPrefix($0) }) {
                appliedCanonicalRule = true
                diplomaticTokens.append(sequence)
                remaining.removeFirst(sequence.count)
                continue
            }

            let singleCharacter = String(firstCharacter)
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

struct CirthFontRenderer {
    let tables: EreborTablesData

    private let mappings: [String: String]

    init(tables: EreborTablesData) {
        self.tables = tables
        self.mappings = tables.singleCharacters
            .merging(tables.sequences) { _, sequence in sequence }
            .merging(tables.longVowels) { _, vowel in vowel }
            .merging(tables.longConsonants) { _, consonant in consonant }
    }

    func render(diplomatic: String) -> String {
        diplomatic.components(separatedBy: " ").map { word in
            word.components(separatedBy: self.tables.wordSeparator).map { self.mappings[$0] ?? $0 }.joined()
        }.joined(separator: " ")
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
