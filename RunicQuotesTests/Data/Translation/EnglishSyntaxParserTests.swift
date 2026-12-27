//
//  EnglishSyntaxParserTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

@testable import RunicQuotes
import Testing

@Suite(.tags(.dataset))
struct EnglishSyntaxParserTests {
    @Test(arguments: [
        ("won’t", ["will", "not"]),
        ("didn't", ["did", "not"]),
        ("we‘re", ["we", "are"]),
        ("Iʼm", ["i", "am"]),
        ("they've", ["they", "have"]),
        ("you'll", ["you", "will"]),
        ("he’d", ["he", "would"]),
    ])
    func contractionsExpandBeforeGrammarAnalysis(input: String, expected: [String]) {
        let parsed = EnglishSyntaxParser().parse(input)
        #expect(parsed.tokens.map(\.raw) == expected)
        #expect(parsed.warnings == ["Expanded an English contraction for analysis."])
    }

    @Test
    func pronounContractionAndNounPossessiveHaveDifferentMeanings() throws {
        let provider = try AssetTranslationDatasetProvider()
        let lookup = HistoricalLexiconLookup(lexiconStore: provider, sourceCatalog: HistoricalSourceCatalog(sourceManifest: provider.sourceManifest()))
        let parsed = EnglishSyntaxParser().parse("He's the king’s son", lexiconLookup: lookup)
        #expect(parsed.tokens.map(\.raw) == ["he", "is", "the", "king's", "son"])
        #expect(parsed.tokens.map(\.normalized) == ["he", "be", "the", "king", "son"])
        #expect(parsed.subjectTokens.map(\.raw) == ["he"])
        #expect(parsed.verbTokens.map(\.raw) == ["is"])
        #expect(parsed.warnings.contains { $0.contains("Possessive") })
    }

    @Test
    func trailingApostrophesRemainSeparateFromWordsEndingInS() {
        let parsed = EnglishSyntaxParser().parse("‘wolves’ and kings’ swords")
        #expect(parsed.tokens.map(\.normalized) == ["'", "wolves", "'", "and", "kings", "'", "swords"])
        #expect(parsed.warnings.contains { $0.contains("quotation marks") })
        #expect(!parsed.warnings.contains { $0.contains("Possessive") })
    }

    @Test
    func digitsAndSymbolsCannotMergeWithWordsOrSplitGraphemes() {
        let parsed = EnglishSyntaxParser().parse(" \tWolf42B\n  👩🏽‍💻  +12! ")
        #expect(parsed.normalizedText == "Wolf42B 👩🏽‍💻 +12!")
        #expect(parsed.tokens.map(\.raw) == ["Wolf", "42", "B", "👩🏽‍💻", "+", "12", "!"])
        #expect(parsed.tokens.filter { $0.type == .word }.map(\.rawLowercased) == ["wolf", "b"])
        #expect(parsed.warnings.filter { $0.contains("Symbols") }.count == 1)
    }
}
