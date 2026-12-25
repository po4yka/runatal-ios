//
//  YoungerFutharkTranslationEngine.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct YoungerFutharkTranslationEngine: TranslationEngine {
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
        guard let reading = self.reading(for: token, request: request, grammaticalForm: grammaticalForm) else {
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

        let phonology = self.phonologyStage.rewrite(reading.form)
        return TranslationTokenResolution(
            sourceToken: token.raw,
            normalizedToken: reading.form,
            diplomaticToken: phonology.form,
            glyphToken: self.renderer.render(phonology.form, variant: request.youngerVariant),
            resolutionStatus: grammarSupported ? reading.status : .approximated,
            notes: Array(Set(reading.notes + phonology.notes)),
            provenance: reading.provenance.uniquedBy(\.stableID),
            historicalStage: reading.stage,
        )
    }

    private struct LexicalReading {
        let form: String
        var status: TranslationResolutionStatus = .reconstructed
        var stage: HistoricalStage = .oldNorse
        var notes: [String] = []
        let provenance: [TranslationProvenanceEntry]
    }

    private func reading(
        for token: ParsedEnglishToken,
        request: TranslationRequest,
        grammaticalForm: OldNorseGrammaticalForm?,
    ) -> LexicalReading? {
        let rules = self.lexiconLookup.grammarRules()
        if let pronoun = rules.pronounMap[token.normalized] {
            let source = self.lexiconLookup.provenanceFor(
                sourceID: "barnes_nion",
                detail: "Barnes NION I §3.2.1: configured personal-pronoun reading",
            )
            return LexicalReading(form: pronoun, provenance: [source])
        }
        if let grammaticalForm, rules.governedPrepositions[token.normalized] != nil {
            return LexicalReading(form: grammaticalForm.form, provenance: [self.provenance(for: grammaticalForm)])
        }
        if request.fidelity != .strict, let name = lexiconLookup.resolveName(token.normalized) {
            return self.approximation(name, note: "Project-authored readable name adaptation; no historical name attestation is claimed.", detail: "Curated name adaptation")
        }
        if let entry = lexiconLookup.oldNorseFor(
            token.normalized,
            fidelity: request.fidelity,
            evidenceCap: request.evidenceCap,
        ) {
            var provenance = [self.lexiconLookup.provenanceFor(entry: entry)]
            if let grammaticalForm {
                provenance.append(self.provenance(for: grammaticalForm))
            }
            let note = grammaticalForm == nil ? "Lexical lemma gloss; no uncited inflection is guessed." : "Applied a cited finite or case-agreement form."
            return LexicalReading(
                form: grammaticalForm?.form ?? entry.lemma,
                status: entry.attestationStatus == .attested ? .attested : .reconstructed,
                notes: [note],
                provenance: provenance,
            )
        }
        guard request.fidelity != .strict else { return nil }
        return self.fallback(for: token, fidelity: request.fidelity)
    }

    private func provenance(for form: OldNorseGrammaticalForm) -> TranslationProvenanceEntry {
        self.lexiconLookup.provenanceFor(sourceID: form.sourceID, detail: form.citations.joined(separator: "; "))
    }

    private func fallback(for token: ParsedEnglishToken, fidelity: TranslationFidelity) -> LexicalReading {
        // Bare mappings have no citation. Only readable and decorative modes may use them.
        if let preposition = lexiconLookup.grammarRules().prepositionMap[token.normalized] {
            return self.approximation(preposition, detail: "Preposition mapping")
        }
        if token.isProperNameCandidate {
            return self.approximation(
                token.normalized,
                stage: .modernEnglish,
                note: "Preserved an uncatalogued proper name phonetically.",
                detail: "Proper-name preservation fallback",
            )
        }
        if let paraphrase = lexiconLookup.fallbackParaphrase(token.normalized, stage: .oldNorse) {
            return self.approximation(paraphrase, note: "Used descriptive paraphrase for '\(token.raw)'.", detail: "Readable-mode paraphrase")
        }
        let note = fidelity == .decorative
            ? "Decorative mode preserved '\(token.raw)' phonetically."
            : "Readable mode preserved '\(token.raw)' phonetically."
        return self.approximation(token.normalized, stage: .modernEnglish, note: note, detail: "Phonological preservation fallback")
    }

    private func approximation(_ form: String, stage: HistoricalStage = .oldNorse, note: String? = nil, detail: String) -> LexicalReading {
        LexicalReading(
            form: form,
            status: .approximated,
            stage: stage,
            notes: [note].compactMap { $0 },
            provenance: [self.lexiconLookup.provenanceFor(sourceID: "internal_heuristics", detail: detail)],
        )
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
        current = self.rewriteConsonants(current, notes: &notes)
        return PhonologyStageOutput(form: current, notes: Array(Set(notes)))
    }

    private func rewriteConsonants(_ text: String, notes: inout [String]) -> String {
        var current = text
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

        return current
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

struct YoungerFutharkRenderer {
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
