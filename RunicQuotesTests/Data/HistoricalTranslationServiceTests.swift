//
//  HistoricalTranslationServiceTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

@testable import RunicQuotes
import Testing

@Suite(.tags(.repository))
struct HistoricalTranslationServiceTests {
    private let service = HistoricalTranslationService()

    @Test
    func strictYoungerTranslationUsesCuratedGoldExample() {
        let result = self.service.translate(
            text: "The wolf hunts at night",
            script: .younger,
            fidelity: .strict,
        )

        #expect(result.derivationKind == .goldExample)
        #expect(result.historicalStage == .oldNorse)
        #expect(result.datasetVersion == "2026.10-runes-r10.1")
        #expect(result.glyphOutput.contains("ᚢᛚᚠᚱ"))
        #expect(result.provenance.contains { $0.referenceID == "yf_ref_wolf_night" })
    }

    @Test
    func strictPrepositionsRequireLocalGrammarOrCitedLexicon() {
        for text in ["on", "wolf on", "on a mountain"] {
            let result = self.service.translate(text: text, script: .younger, fidelity: .strict)
            #expect(!result.isAvailable)
            #expect(result.unresolvedTokens.contains("on"))
        }
        let lexical = self.service.translate(text: "in", script: .younger, fidelity: .strict)
        #expect(lexical.isAvailable)
        #expect(lexical.provenance.contains { $0.sourceID == "zoega" && $0.detail == "í" })
        let governed = self.service.translate(text: "He hunts into a great mountain", script: .younger, fidelity: .strict)
        #expect(governed.isAvailable)
        #expect(governed.tokenBreakdown.first { $0.sourceToken == "into" }?.provenance.first?.sourceID == "barnes_nion")
        let readable = self.service.translate(text: "on", script: .younger, fidelity: .readable)
        #expect(readable.isAvailable)
        #expect(readable.evidenceTier == .approximate)
    }

    @Test
    func strictElderTranslationReturnsUnavailableForUnsupportedWords() {
        let result = self.service.translate(
            text: "signal",
            script: .elder,
            fidelity: .strict,
        )

        #expect(result.resolutionStatus == .unavailable)
        #expect(result.unresolvedTokens == ["signal"])
        #expect(result.glyphOutput.isEmpty)
    }

    @Test
    func cirthPhraseMappingIsPreferredWhenCurated() {
        let result = self.service.translate(
            text: "Under the mountain",
            script: .cirth,
            fidelity: .strict,
        )

        #expect(result.derivationKind == .phraseTemplate)
        #expect(result.diplomaticForm == "u·n·d·e·r th·e m·ou·n·t·ai·n")
        #expect(result.provenance.contains { $0.referenceID == "cirth_ref_under_mountain" })
        #expect(!result.glyphOutput.isEmpty)
    }

    @Test
    func reusingPhraseIndexesPreservesRequestTextAndPunctuation() {
        for (text, script) in [("The wolf hunts at night", RunicScript.younger), ("Under the mountain", .cirth)] {
            let baseline = self.service.translate(text: text, script: script, fidelity: .strict)
            let input = text.uppercased().replacingOccurrences(of: " ", with: "  ") + "!?"
            let repeated = HistoricalTranslationService().translate(text: input, script: script, fidelity: .strict)
            #expect(repeated.isAvailable)
            #expect(repeated.sourceText == input)
            #expect(repeated.glyphOutput == baseline.glyphOutput + "!?")
            #expect(repeated.derivationKind == baseline.derivationKind)
            #expect(repeated.provenance == baseline.provenance)
        }
    }

    @Test
    func cirthUsesLongestSequencesThroughoutLongTokens() {
        let token = String(repeating: "NGWghwKHW", count: 100)
        let result = self.service.translate(text: token, script: .cirth, fidelity: .readable)
        #expect(result.glyphOutput == String(repeating: "\u{E09A}\u{E099}\u{E098}", count: 100))
        #expect(result.tokenBreakdown.first?.glyphToken == result.glyphOutput)
    }

    @Test
    func youngerVariantChangesGlyphsOnly() {
        let longBranch = self.service.translate(
            text: "king night",
            script: .younger,
            fidelity: .strict,
            youngerVariant: .longBranch,
        )
        let shortTwig = self.service.translate(
            text: "king night",
            script: .younger,
            fidelity: .strict,
            youngerVariant: .shortTwig,
        )

        #expect(longBranch.normalizedForm == shortTwig.normalizedForm)
        #expect(longBranch.diplomaticForm == shortTwig.diplomaticForm)
        #expect(longBranch.glyphOutput != shortTwig.glyphOutput)
    }

    @Test
    func unsupportedLanguageRejectsWithGuidance() {
        let result = self.service.translate(
            text: "волк ночью",
            script: .younger,
            fidelity: .strict,
        )

        #expect(result.supportLevel == .unsupported)
        #expect(result.evidenceTier == .unsupported)
        #expect(result.inputLanguage == .unsupported)
        #expect(result.userFacingWarnings.contains { $0.contains("English input only") })
    }

    @Test
    func readableYoungerHandlesNegationAndCopula() {
        let result = self.service.translate(
            text: "He is not lost",
            script: .younger,
            fidelity: .readable,
        )

        #expect(result.isAvailable)
        #expect(result.inputLanguage == .english)
        #expect(result.tokenBreakdown.contains { $0.sourceToken.lowercased() == "not" })
    }

    @Test
    func readableYoungerMergesConfiguredMultiwordExpression() {
        let result = self.service.translate(
            text: "Honor the old ways",
            script: .younger,
            fidelity: .readable,
        )

        #expect(result.isAvailable)
        #expect(result.userFacingWarnings.contains { $0.contains("Imperative") })
        #expect(result.tokenBreakdown.contains { $0.sourceToken.lowercased() == "old ways" })
    }
}

extension HistoricalTranslationServiceTests {
    @Test
    func unsupportedLettersDifferFromMissingVocabulary() {
        for (word, letter) in [("café", "é"), ("Éowyn", "É"), ("волк", "в")] {
            let result = self.service.translate(text: word, script: .younger, fidelity: .strict)
            #expect(result.inputLanguage == .unsupported)
            #expect(result.userFacingWarnings.contains { $0.contains(letter) })
            #expect(!result.isAvailable)
        }
        for word in ["wolf’s", "wolf's", "wolfʼs", "xyzzy"] {
            let result = self.service.translate(text: word, script: .younger, fidelity: .strict)
            #expect(result.inputLanguage == .english)
        }
        let unknown = self.service.translate(text: "xyzzy", script: .younger, fidelity: .strict)
        #expect(!unknown.isAvailable && unknown.unresolvedTokens.contains("xyzzy"))
    }
}
