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

struct CirthFontRenderer {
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
