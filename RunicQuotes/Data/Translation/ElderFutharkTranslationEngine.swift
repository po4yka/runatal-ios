//
//  ElderFutharkTranslationEngine.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct ElderFutharkTranslationEngine: TranslationEngine {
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

    init(lookup: HistoricalLexiconLookup, templates: RunicPhraseTemplateResolver, examples: TranslationGoldExampleResolver) {
        self.goldExampleResolver = examples
        self.phraseTemplateResolver = templates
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

        let parsed = self.parser.parse(request.sourceText, lexiconLookup: self.lexiconLookup)
        // Strict results require a complete example or phrase. Never compose them from tokens.
        let baseConfidence: Double
        switch request.fidelity {
        case .strict:
            return self.strictUnavailableResult(request, warnings: parsed.warnings)
        case .readable:
            baseConfidence = 0.74
        case .decorative:
            baseConfidence = 0.6
        }

        let resolutions = parsed.tokens.map { token in
            if token.type == .punctuation {
                return token.asPunctuationResolution()
            }

            let output = self.lexicalStage.reconstruct(token: token, fidelity: request.fidelity, evidenceCap: request.evidenceCap)
            let normalized = output.form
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
                baseConfidence: baseConfidence,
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

private struct ProtoNorseStageOutput {
    let form: String
    let historicalStage: HistoricalStage
    let notes: [String]
    let resolutionStatus: TranslationResolutionStatus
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

        if let entry {
            return ProtoNorseStageOutput(
                form: entry.form,
                historicalStage: .protoNorse,
                notes: [],
                resolutionStatus: entry.attestationStatus == .attested
                    ? .attested
                    : (entry.strictEligible ? .reconstructed : .approximated),
                provenance: [self.lexiconLookup.provenanceFor(entry: entry)],
            )
        }

        return self.approximation(for: token)
    }

    private func approximation(for token: ParsedEnglishToken) -> ProtoNorseStageOutput {
        if let paraphrase = self.lexiconLookup.fallbackParaphrase(token.normalized, stage: .protoNorse) {
            return ProtoNorseStageOutput(
                form: paraphrase.lowercased(),
                historicalStage: .protoNorse,
                notes: ["Used descriptive paraphrase for '\(token.raw)'."],
                resolutionStatus: .approximated,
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
            provenance: [
                self.lexiconLookup.provenanceFor(
                    sourceID: "internal_heuristics",
                    detail: "Modern English spelling fallback; meaning not translated",
                ),
            ],
        )
    }
}

struct ElderRuneRenderer {
    func render(_ text: String) -> String {
        RunicTransliterator.transliterate(text, to: .elder).glyphOutput
    }
}
