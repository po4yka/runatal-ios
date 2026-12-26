//
//  RunicPhraseTemplateResolver.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct TranslationGoldExampleResolver {
    private let examples: [String: TranslationGoldExampleEntry]
    private let datasetVersion: String
    private let cirthRenderer: CirthFontRenderer

    init(runicCorpusStore: RunicCorpusStore, cirthRenderer: CirthFontRenderer) {
        self.examples = Dictionary(
            runicCorpusStore.goldExamples().map { (PhraseMatchInput($0.sourceText).key, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        self.datasetVersion = runicCorpusStore.datasetManifest().version
        self.cirthRenderer = cirthRenderer
    }

    func resolve(request: TranslationRequest, engineVersion: String) -> TranslationResult? {
        guard let example = examples[PhraseMatchInput(request.sourceText).key], let result = example.results.first(where: {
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

        let glyphOutput: String = if request.script == .cirth {
            self.cirthRenderer.render(diplomatic: result.diplomaticForm)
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
            tokenBreakdown: self.tokenBreakdown(for: result, request: request),
            attestationRefs: result.attestationRefs.isEmpty
                ? result.provenance.compactMap(\.referenceID).uniqued()
                : result.attestationRefs,
            inputLanguage: TranslationSourceLanguage(rawValue: result.inputLanguageRaw ?? "") ?? request.sourceLanguage,
            userFacingWarnings: result.userFacingWarnings,
            engineVersion: engineVersion,
            datasetVersion: self.datasetVersion,
        ).preservingTerminalPunctuation(from: request.sourceText)
    }

    private func tokenBreakdown(for result: TranslationGoldExampleResult, request: TranslationRequest) -> [TranslationTokenBreakdown] {
        result.tokenBreakdown.map { token in
            let glyphToken: String = if request.script == .cirth {
                self.cirthRenderer.render(diplomatic: token.diplomaticToken)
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
    }
}

struct RunicPhraseTemplateResolver {
    private let younger: [String: [HistoricalPhraseTemplateEntry]]
    private let elder: [String: [HistoricalPhraseTemplateEntry]]
    private let sourceCatalog: HistoricalSourceCatalog
    private let datasetVersion: String

    init(runicCorpusStore: RunicCorpusStore, sourceCatalog: HistoricalSourceCatalog) {
        self.younger = Dictionary(grouping: runicCorpusStore.youngerPhraseTemplates()) { PhraseMatchInput($0.sourceText).key }
        self.elder = Dictionary(grouping: runicCorpusStore.elderAttestedForms()) { PhraseMatchInput($0.sourceText).key }
        self.sourceCatalog = sourceCatalog
        self.datasetVersion = runicCorpusStore.datasetManifest().version
    }

    func resolveYounger(
        request: TranslationRequest,
        renderer: YoungerFutharkRenderer,
    ) -> TranslationResult? {
        guard let template = findTemplate(request: request, templates: self.younger) else {
            return nil
        }
        return self.toTranslationResult(
            template: template,
            request: request,
            datasetVersion: self.datasetVersion,
            engineVersion: "yf-template-v4",
        ) { renderer.render($0, variant: request.youngerVariant) }
    }

    func resolveElder(
        request: TranslationRequest,
        renderer: ElderRuneRenderer,
    ) -> TranslationResult? {
        guard let template = findTemplate(request: request, templates: self.elder) else {
            return nil
        }
        return self.toTranslationResult(
            template: template,
            request: request,
            datasetVersion: self.datasetVersion,
            engineVersion: "ef-template-v4",
        ) { renderer.render($0) }
    }

    private func findTemplate(
        request: TranslationRequest,
        templates: [String: [HistoricalPhraseTemplateEntry]],
    ) -> HistoricalPhraseTemplateEntry? {
        guard let candidates = templates[PhraseMatchInput(request.sourceText).key] else { return nil }
        let eligibleCandidates = candidates.filter {
            $0.script == request.script.translationScriptName &&
                (request.fidelity != .strict && request.evidenceCap != .attestedOnly || $0.inventory.isStrictEligible)
                && (request.evidenceCap != .attestedOnly || $0.attestationStatus == .attested)
        }
        return eligibleCandidates.first(where: { $0.fidelity == request.fidelity.rawValue }) ??
            eligibleCandidates.first(where: { $0.fidelity == TranslationFidelity.strict.rawValue })
    }

    private func toTranslationResult(
        template: HistoricalPhraseTemplateEntry,
        request: TranslationRequest,
        datasetVersion: String,
        engineVersion: String,
        glyphRenderer: (String) -> String,
    ) -> TranslationResult {
        let provenance = template.referenceIDs.map { referenceID in
            self.sourceCatalog.provenanceFor(
                sourceID: "internal_heuristics",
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
                self.sourceCatalog.provenanceFor(sourceID: "internal_heuristics", referenceID: referenceID)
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
        return TranslationResult(
            sourceText: request.sourceText,
            script: request.script,
            fidelity: request.fidelity,
            derivationKind: TranslationDerivationKind(rawValue: template.derivationKind) ?? .phraseTemplate,
            historicalStage: HistoricalStage(rawValue: template.historicalStage) ?? .modernEnglish,
            normalizedForm: template.normalizedForm,
            diplomaticForm: template.diplomaticForm,
            glyphOutput: stitchTokens(breakdown.map(\.glyphToken)),
            requestedVariant: request.script == .younger ? request.youngerVariant.rawValue : nil,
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

extension TranslationResult {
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
