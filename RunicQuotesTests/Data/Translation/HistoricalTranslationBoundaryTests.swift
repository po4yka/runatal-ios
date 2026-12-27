//
//  HistoricalTranslationBoundaryTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.tags(.dataset))
struct HistoricalTranslationBoundaryTests {
    private let provider: AssetTranslationDatasetProvider
    private let service: HistoricalTranslationService
    private let lookup: HistoricalLexiconLookup

    init() throws {
        let provider = try AssetTranslationDatasetProvider()
        self.provider = provider
        self.service = HistoricalTranslationService(lexiconStore: provider, runicCorpusStore: provider, ereborStore: provider)
        self.lookup = HistoricalLexiconLookup(
            lexiconStore: provider,
            sourceCatalog: HistoricalSourceCatalog(sourceManifest: provider.sourceManifest()),
        )
    }

    @Test
    func synonymLookupRespectsInventoryAndAttestationLimits() throws {
        #expect(self.lookup.fallbackSynonym("wolves") == "wolf")
        #expect(self.lookup.fallbackSynonym("wolf") == nil)
        #expect(self.lookup.protoNorseFor("wolves", fidelity: .strict, evidenceCap: .fullDataset)?.form == "wulfaz")
        #expect(self.lookup.protoNorseFor("wolves", fidelity: .readable, evidenceCap: .attestedOnly) == nil)
        #expect(self.lookup.protoNorseFor("hunts", fidelity: .strict, evidenceCap: .fullDataset) == nil)
        #expect(self.lookup.protoNorseFor("hunts", fidelity: .readable, evidenceCap: .fullDataset)?.english == "hunt")
        let wolf = try #require(self.lookup.oldNorseFor("wolves", fidelity: .strict, evidenceCap: .fullDataset))
        let paradigm = try #require(wolf.paradigmID)
        #expect(self.lookup.paradigmTables().nounParadigms[paradigm]?.pluralSuffix == "ar")
    }

    @Test
    func unknownSourceCannotImplyAnExternalCitation() throws {
        let manifest = try JSONDecoder().decode(TranslationSourceManifest.self, from: Data(#"{"sources":[]}"#.utf8))
        let catalog = HistoricalSourceCatalog(sourceManifest: manifest)
        let provenance = catalog.provenanceFor(sourceID: "unknown", detail: "No source available")
        #expect(provenance.sourceID == "internal_heuristics")
        #expect(provenance.license == "Project-owned")
        #expect(provenance.attestationStatus == nil)
        #expect(provenance.detail == "No source available")
    }

    @Test
    func strictElderRejectsTheEntireUncataloguedPhraseEvenWhenIndividualWordsResolve() {
        let text = "wolf wolf Zelda"
        let strict = self.service.translate(text: text, script: .elder, fidelity: .strict)
        #expect(strict.resolutionStatus == .unavailable)
        #expect(strict.unresolvedTokens == [text])
        #expect(strict.glyphOutput.isEmpty)
        #expect(strict.tokenBreakdown.isEmpty)
        #expect(strict.provenance.isEmpty)
        #expect(strict.confidence == 0)
        for fidelity in [TranslationFidelity.readable, .decorative] {
            let result = self.service.translate(text: text, script: .elder, fidelity: fidelity)
            #expect(result.normalizedForm == "wulfaz wulfaz zelda")
            #expect(result.evidenceTier == .approximate)
            #expect(result.tokenBreakdown.count == 3)
            #expect(result.tokenBreakdown.last?.resolutionStatus == .approximated)
        }
    }

    @Test
    func elderPreservesUncataloguedNameAndPunctuationWithoutHistoricalClaims() {
        let result = self.service.translate(text: "Zelda, wolf!", script: .elder, fidelity: .decorative)
        #expect(result.normalizedForm == "zelda, wulfaz!")
        #expect(result.historicalStage == .mixed)
        #expect(result.evidenceTier == .approximate)
        #expect(result.tokenBreakdown.map(\.sourceToken) == ["Zelda", ",", "wolf", "!"])
        #expect(result.tokenBreakdown.first?.provenance.first?.detail == "Proper-name preservation fallback")
        #expect(result.tokenBreakdown.last?.provenance.isEmpty == true)
        #expect(result.notes.contains { $0.contains("uncatalogued proper name") })
    }

    @Test
    func readableNameAdaptationDoesNotBecomeAnAttestedOldNorseName() {
        let readable = self.service.translate(text: "John", script: .younger, fidelity: .readable)
        #expect(readable.normalizedForm == "jón")
        #expect(readable.evidenceTier == .approximate)
        #expect(readable.primaryProvenance?.sourceID == "internal_heuristics")
        #expect(!self.service.translate(text: "John", script: .younger, fidelity: .strict).isAvailable)
    }

    @Test(arguments: [
        ("He hunt", "finite verb form"),
        ("He loves a wolf", "object-case construction"),
        ("The night", "noun form"),
        ("The great wolf", "adjective form"),
    ])
    func unsupportedGrammarLowersConfidence(input: String, diagnostic: String) {
        let result = self.service.translate(text: input, script: .younger, fidelity: .readable)
        #expect(result.userFacingWarnings.contains { $0.contains(diagnostic) })
        #expect(result.evidenceTier == .approximate)
        #expect(result.supportLevel == .partial)
    }

    @Test
    func strictCompositionRequiresEvidenceForEveryWordButNotPunctuation() throws {
        let entry = try #require(self.lookup.oldNorseFor("wolf", fidelity: .strict, evidenceCap: .fullDataset))
        let citation = self.lookup.provenanceFor(entry: entry)
        let heuristic = self.lookup.provenanceFor(sourceID: "internal_heuristics", detail: "Only a guess")
        let blank = self.lookup.provenanceFor(sourceID: entry.sourceID, detail: " \t ")
        let evidence = TranslationEvidenceRequest(
            script: .younger, derivationKind: .tokenComposed, historicalStage: .oldNorse,
            engineVersion: self.service.engineVersion(for: .younger), requestedVariant: YoungerFutharkVariant.longBranch.rawValue,
            baseConfidence: 0.9, fallbackStatus: .reconstructed, defaultNote: "Composed", analysisWarnings: ["Repeated word"],
        )
        let synthesizer = TranslationEvidenceSynthesizer(datasetVersion: self.lookup.datasetVersion())
        let request = TranslationRequest(sourceText: "wolf wolf!", script: .younger)
        func word(_ sources: [TranslationProvenanceEntry]) -> TranslationTokenResolution {
            TranslationTokenResolution(
                sourceToken: "wolf", normalizedToken: "úlfr", diplomaticToken: "ulfr",
                glyphToken: "ᚢᛚᚠᚱ", resolutionStatus: .reconstructed, provenance: sources,
            )
        }
        let punctuation = try #require(EnglishSyntaxParser().parse("!").tokens.first).asPunctuationResolution()
        let cited = synthesizer.buildResult(request: request, resolutions: [word([citation]), word([citation]), punctuation], evidenceRequest: evidence)
        #expect(cited.glyphOutput == "ᚢᛚᚠᚱ ᚢᛚᚠᚱ!")
        #expect(cited.provenance == [citation])
        #expect(cited.attestationRefs == [entry.id])
        for sources in [[], [heuristic], [blank]] {
            let result = synthesizer.buildResult(request: request, resolutions: [word([citation]), word(sources), punctuation], evidenceRequest: evidence)
            #expect(result.resolutionStatus == .unavailable)
            #expect(result.evidenceTier == .unsupported)
            #expect(result.confidence == 0)
            #expect(result.normalizedForm.isEmpty && result.diplomaticForm.isEmpty && result.glyphOutput.isEmpty)
            #expect(result.provenance.isEmpty && result.attestationRefs.isEmpty && result.tokenBreakdown.isEmpty)
            #expect(result.unresolvedTokens == [request.sourceText])
            #expect(result.userFacingWarnings.contains("Repeated word"))
            #expect(result.userFacingWarnings.contains { $0.contains("cited evidence") })
            #expect(result.requestedVariant == evidence.requestedVariant)
            #expect(result.datasetVersion == self.lookup.datasetVersion())
        }
    }

    @Test
    func unavailableEreborSequenceRejectsWholeStrictResultAndKeepsReadableFallback() {
        let renderer = CirthFontRenderer(tables: self.provider.ereborTables())
        let engine = EreborCirthTranslationEngine(
            runicCorpusStore: self.provider, ereborStore: self.provider, renderer: renderer,
            examples: TranslationGoldExampleResolver(runicCorpusStore: self.provider, cirthRenderer: renderer),
        )
        let strict = engine.translate(TranslationRequest(sourceText: "wolf café", script: .cirth))
        #expect(strict.resolutionStatus == .unavailable)
        #expect(strict.glyphOutput.isEmpty)
        #expect(strict.unresolvedTokens == ["café"])
        #expect(strict.notes.contains { $0.contains("Unsupported Erebor sequence") })

        let decorative = engine.translate(TranslationRequest(sourceText: "wolf café", script: .cirth, fidelity: .decorative))
        #expect(decorative.evidenceTier == .approximate)
        #expect(decorative.glyphOutput.hasSuffix("é"))
        #expect(decorative.diplomaticForm.hasSuffix("c·a·f·é"))
        #expect(decorative.unresolvedTokens.isEmpty)
        #expect(decorative.notes.contains { $0.contains("character fallback") })
    }

    @Test(arguments: [(RunicScript.cirth, "Under the mountain"), (.younger, "The wolf hunts at night")])
    func attestedOnlyRejectsCuratedReconstruction(script: RunicScript, input: String) {
        let normal = self.service.translate(text: input, script: script)
        #expect(normal.evidenceTier == .reconstructed)
        let restricted = self.service.translate(text: input, script: script, evidenceCap: .attestedOnly)
        #expect(restricted.resolutionStatus == .unavailable)
        #expect(restricted.confidence == 0)
        #expect(restricted.glyphOutput.isEmpty)
    }
}
