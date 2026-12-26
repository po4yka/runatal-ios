//
//  HistoricalLexiconLookup.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct HistoricalSourceCatalog {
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

struct HistoricalLexiconLookup {
    private let lexiconStore: HistoricalLexiconStore
    private let sourceCatalog: HistoricalSourceCatalog
    private let oldNorseEntries: [String: OldNorseLexiconEntry]
    private let protoNorseEntries: [String: ProtoNorseLexiconEntry]
    let multiwordExpressions: [[String]]
    let recognizedEnglishVerbs: Set<String>
    let recognizedEnglishTerms: Set<String>

    init(lexiconStore: HistoricalLexiconStore, sourceCatalog: HistoricalSourceCatalog) {
        self.lexiconStore = lexiconStore
        self.sourceCatalog = sourceCatalog
        self.oldNorseEntries = Dictionary(
            uniqueKeysWithValues: lexiconStore.oldNorseLexicon().map { ($0.english.lowercased(), $0) },
        )
        self.protoNorseEntries = Dictionary(
            uniqueKeysWithValues: lexiconStore.protoNorseLexicon().map { ($0.english.lowercased(), $0) },
        )
        let grammar = lexiconStore.grammarRules()
        let fallback = lexiconStore.fallbackTemplates()
        let headwords = Set(self.oldNorseEntries.keys).union(self.protoNorseEntries.keys)
        self.multiwordExpressions = headwords.filter { $0.contains(" ") }.union(grammar.multiwordExpressions)
            .map { $0.split(separator: " ").map(String.init) }
            .filter { !$0.isEmpty }
            .sorted { $0.count > $1.count }
        let verbs = Set(self.oldNorseEntries.values.filter { $0.partOfSpeech == "verb" }.map(\.english))
        let aliases = fallback.synonyms.filter { verbs.contains($0.value) }.keys
        self.recognizedEnglishVerbs = verbs.union(aliases).union(grammar.auxiliaryMap.keys)
        var terms = headwords
        terms.formUnion(fallback.synonyms.keys)
        terms.formUnion(fallback.paraphrasesByStage.values.flatMap(\.keys))
        terms.formUnion(lexiconStore.nameAdaptations().names.keys)
        terms.formUnion(grammar.pronounMap.keys)
        terms.formUnion(grammar.prepositionMap.keys)
        terms.formUnion(grammar.negationMap.keys)
        terms.formUnion(grammar.auxiliaryMap.keys)
        terms.formUnion(grammar.removableWords)
        terms.formUnion(grammar.interrogatives)
        terms.formUnion(grammar.multiwordExpressions)
        terms.formUnion(grammar.englishFunctionWords)
        self.recognizedEnglishTerms = terms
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

    private func resolveSynonym(_ token: String) -> String {
        self.lexiconStore.fallbackTemplates().synonyms[token] ?? token
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
