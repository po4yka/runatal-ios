//
//  TranslationEvidenceSynthesizer.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct TranslationTokenResolution {
    let sourceToken: String
    let normalizedToken: String
    let diplomaticToken: String
    let glyphToken: String
    let resolutionStatus: TranslationResolutionStatus
    let notes: [String]
    let unresolvedToken: String?
    let provenance: [TranslationProvenanceEntry]
    let historicalStage: HistoricalStage?

    var breakdown: TranslationTokenBreakdown {
        TranslationTokenBreakdown(
            sourceToken: self.sourceToken,
            normalizedToken: self.normalizedToken,
            diplomaticToken: self.diplomaticToken,
            glyphToken: self.glyphToken,
            resolutionStatus: self.resolutionStatus,
            provenance: self.provenance,
        )
    }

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

struct TranslationEvidenceRequest {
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

struct TranslationEvidenceSynthesizer {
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
            return self.uncitedResult(request: request, evidenceRequest: evidenceRequest, historicalStage: historicalStage, userFacingWarnings: userFacingWarnings)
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
            tokenBreakdown: available.map(\.breakdown),
            attestationRefs: attestationRefs,
            inputLanguage: evidenceRequest.inputLanguage,
            userFacingWarnings: userFacingWarnings,
            engineVersion: evidenceRequest.engineVersion,
            datasetVersion: self.datasetVersion,
        )
    }

    private func uncitedResult(
        request: TranslationRequest,
        evidenceRequest: TranslationEvidenceRequest,
        historicalStage: HistoricalStage,
        userFacingWarnings: [String],
    ) -> TranslationResult {
        TranslationResult(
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
            unresolvedTokens: [request.sourceText],
            provenance: [],
            tokenBreakdown: [],
            attestationRefs: [],
            inputLanguage: evidenceRequest.inputLanguage,
            userFacingWarnings: userFacingWarnings + ["Strict mode requires cited evidence for visible output."],
            engineVersion: evidenceRequest.engineVersion,
            datasetVersion: self.datasetVersion,
        )
    }
}

extension ParsedEnglishToken {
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

extension TranslationProvenanceEntry {
    var stableID: String {
        [sourceID, referenceID ?? "", role, detail ?? "", label].joined(separator: "|")
    }
}

extension [TranslationProvenanceEntry] {
    func uniquedBy<T: Hashable>(_ keyPath: KeyPath<Element, T>) -> [Element] {
        var seen = Set<T>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}

extension [String] {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

func confidenceFor(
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

func stitchTokens(_ tokens: [String]) -> String {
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
