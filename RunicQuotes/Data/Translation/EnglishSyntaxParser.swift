//
//  EnglishSyntaxParser.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import Foundation

struct EnglishSyntaxParser {
    func parse(_ text: String) -> ParsedEnglishText {
        self.parse(
            text,
            grammarRules: .empty,
            recognizedTerms: [],
            multiwordExpressions: [],
        )
    }

    func parse(_ text: String, lexiconLookup: HistoricalLexiconLookup) -> ParsedEnglishText {
        self.parse(
            text,
            grammarRules: lexiconLookup.grammarRules(),
            recognizedTerms: lexiconLookup.recognizedEnglishTerms(),
            multiwordExpressions: lexiconLookup.multiwordExpressions(),
            recognizedVerbs: lexiconLookup.recognizedEnglishVerbs(),
        )
    }

    func parse(
        _ text: String,
        grammarRules: GrammarRulesData,
        recognizedTerms: Set<String>,
        multiwordExpressions: [String],
        recognizedVerbs: Set<String> = [],
    ) -> ParsedEnglishText {
        let normalizedText = text
            .replacingOccurrences(of: "[’‘ʼ]", with: "'", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)

        var warnings = [String]()

        let rawTokens = self.tokenize(normalizedText)
            .flatMap { self.expandContractions(in: $0, warnings: &warnings, pronouns: Set(grammarRules.pronounMap.keys)) }
            .map { value in
                ParsedEnglishToken(
                    raw: value,
                    normalized: value.lowercased(),
                    type: value.contains(where: \.isLetter) && value.allSatisfy { $0.isLetter || $0 == "'" } ? .word : .punctuation,
                    isProperNameCandidate: value.first?.isUppercase == true,
                )
            }

        if rawTokens.contains(where: {
            $0.type == .punctuation && !$0.raw.allSatisfy(\.isNumber) && !self.punctuationCharacters.contains($0.raw)
        }) {
            warnings.append("Symbols and quotation marks are preserved literally; their meaning is not historically translated.")
        }

        let mergedTokens = self.mergeMultiwordExpressions(
            in: rawTokens,
            phrases: multiwordExpressions,
        )

        let tokens = self.normalize(mergedTokens, grammarRules: grammarRules, recognizedVerbs: recognizedVerbs, warnings: &warnings)

        let firstVerbIndex = tokens.firstIndex {
            $0.type == .word && recognizedVerbs.contains($0.normalized)
        } ?? tokens.count
        let firstPrepositionIndex = tokens.firstIndex {
            self.commonPrepositions.contains($0.normalized) || grammarRules.prepositionMap[$0.normalized] != nil
        }

        let shouldWarnAboutImperative =
            firstVerbIndex == 0 && {
                guard let firstWord = tokens.first else { return false }
                return firstWord.type == .word &&
                    !grammarRules.pronounMap.keys.contains(firstWord.normalized) &&
                    !grammarRules.removableWords.contains(firstWord.normalized)
            }()

        if shouldWarnAboutImperative {
            warnings.append("Imperative readings are handled conservatively and may stay approximate.")
        }

        if tokens.contains(where: { $0.isProperNameCandidate && !recognizedTerms.contains($0.normalized) }) {
            warnings.append("Uncurated proper names may be preserved phonetically.")
        }

        return ParsedEnglishText(
            originalText: text,
            normalizedText: normalizedText,
            tokens: tokens,
            subjectTokens: tokens.safeSlice(from: 0, to: firstVerbIndex),
            verbTokens: firstVerbIndex < tokens.count ? [tokens[firstVerbIndex]] : [],
            modifierTokens: firstPrepositionIndex.map { Array(tokens.dropFirst($0)) } ?? [],
            warnings: Array(Set(warnings)),
        )
    }

    private func normalize(
        _ mergedTokens: [ParsedEnglishToken],
        grammarRules: GrammarRulesData,
        recognizedVerbs: Set<String>,
        warnings: inout [String],
    ) -> [ParsedEnglishToken] {
        var tokens = [ParsedEnglishToken]()
        tokens.reserveCapacity(mergedTokens.count)

        for (index, token) in mergedTokens.enumerated() {
            guard token.type == .word else {
                tokens.append(token)
                continue
            }

            var normalized = token.normalized
            if let strippedPossessive = stripPossessive(normalized), strippedPossessive != normalized {
                normalized = strippedPossessive
                warnings.append("Possessive constructions are currently simplified to bare nouns.")
            }

            if let auxiliaryLemma = grammarRules.auxiliaryMap[normalized] {
                let shouldCollapseAuxiliary =
                    self.collapsibleAuxiliaries.contains(normalized) &&
                    self.hasFollowingVerb(after: index, in: mergedTokens, recognizedVerbs: recognizedVerbs)

                if shouldCollapseAuxiliary {
                    warnings.append("Auxiliary chains are simplified to the main lexical verb.")
                    continue
                }
                normalized = auxiliaryLemma
            }

            if let negationLemma = grammarRules.negationMap[normalized] {
                normalized = negationLemma
            }

            tokens.append(
                ParsedEnglishToken(
                    raw: token.raw,
                    normalized: normalized,
                    type: token.type,
                    isProperNameCandidate: token.isProperNameCandidate,
                ),
            )
        }

        return tokens
    }

    private func expandContractions(
        in token: String,
        warnings: inout [String],
        pronouns: Set<String>,
    ) -> [String] {
        let normalized = token.lowercased()
        if self.punctuationCharacters.contains(normalized) {
            return [token]
        }

        if normalized == "won't" {
            warnings.append("Expanded an English contraction for analysis.")
            return ["will", "not"]
        }
        if normalized == "can't" {
            warnings.append("Expanded an English contraction for analysis.")
            return ["can", "not"]
        }
        if normalized.hasSuffix("n't"), normalized.count > 3 {
            warnings.append("Expanded an English contraction for analysis.")
            return [String(normalized.dropLast(3)), "not"]
        }

        guard let apostropheIndex = normalized.firstIndex(of: "'") else {
            return [token]
        }

        let prefix = String(normalized[..<apostropheIndex])
        let suffix = String(normalized[normalized.index(after: apostropheIndex)...])

        switch suffix {
        case "re":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "are"]
        case "m":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "am"]
        case "ve":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "have"]
        case "ll":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "will"]
        case "d":
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "would"]
        case "s" where pronouns.contains(prefix):
            warnings.append("Expanded an English contraction for analysis.")
            return [prefix, "is"]
        default:
            return [token]
        }
    }

    private func mergeMultiwordExpressions(
        in tokens: [ParsedEnglishToken],
        phrases: [String],
    ) -> [ParsedEnglishToken] {
        let phraseParts = phrases.map { $0.split(separator: " ").map(String.init) }
        var merged = [ParsedEnglishToken]()
        var index = 0

        while index < tokens.count {
            let token = tokens[index]
            guard token.type == .word else {
                merged.append(token)
                index += 1
                continue
            }

            var matchedPhrase: [String]?
            for parts in phraseParts where index + parts.count <= tokens.count {
                let slice = Array(tokens[index ..< (index + parts.count)])
                guard slice.allSatisfy({ $0.type == .word }) else { continue }
                if zip(slice.map(\.normalized), parts).allSatisfy(==) {
                    matchedPhrase = parts
                    break
                }
            }

            if let matchedPhrase {
                let rawPhrase = tokens[index ..< (index + matchedPhrase.count)].map(\.raw).joined(separator: " ")
                merged.append(
                    ParsedEnglishToken(
                        raw: rawPhrase,
                        normalized: matchedPhrase.joined(separator: " "),
                        type: .word,
                        isProperNameCandidate: false,
                    ),
                )
                index += matchedPhrase.count
            } else {
                merged.append(token)
                index += 1
            }
        }

        return merged
    }

    private func stripPossessive(_ token: String) -> String? {
        if token.hasSuffix("'s") {
            return String(token.dropLast(2))
        }
        if token.hasSuffix("s'") {
            return String(token.dropLast())
        }
        return nil
    }

    private func hasFollowingVerb(after index: Int, in tokens: [ParsedEnglishToken], recognizedVerbs: Set<String>) -> Bool {
        // A noun phrase or punctuation ends the chain. A later verb elsewhere in
        // the sentence is not evidence that this lexical verb is auxiliary.
        for token in tokens.dropFirst(index + 1) {
            guard token.type == .word else { return false }
            if ["not", "never"].contains(token.normalized) {
                continue
            }
            return recognizedVerbs.contains(token.normalized)
        }
        return false
    }

    /// Tokenize complete graphemes, retaining every non-whitespace character.
    /// Letter/number boundaries are explicit; apostrophes join only letters inside words.
    private func tokenize(_ text: String) -> [String] {
        let characters = Array(text)
        var tokens: [String] = []
        var current = ""
        var isWord: Bool?
        func flush() {
            if !current.isEmpty {
                tokens.append(current)
            }
            current = ""
            isWord = nil
        }
        for (index, character) in characters.enumerated() {
            let joinsWord = character == "'" && isWord == true && index + 1 < characters.count && characters[index + 1].isLetter
            if character.isLetter || character.isNumber {
                let nextIsWord = character.isLetter
                if let isWord, isWord != nextIsWord {
                    flush()
                }
                isWord = nextIsWord
                current.append(character)
            } else if joinsWord {
                current.append(character)
            } else {
                flush()
                if !character.isWhitespace {
                    tokens.append(String(character))
                }
            }
        }
        flush()
        return tokens
    }

    private let punctuationCharacters = Set([".", ",", "!", "?", ";", ":", "-"])
    private let collapsibleAuxiliaries = Set(["do", "does", "did", "have", "has", "had", "will", "would", "shall", "should", "can", "could", "may", "might", "must"])
    private let commonPrepositions = Set(["at", "in", "on", "under", "with", "for", "from", "to", "of"])
}

struct ParsedEnglishText {
    let originalText: String
    let normalizedText: String
    let tokens: [ParsedEnglishToken]
    let subjectTokens: [ParsedEnglishToken]
    let verbTokens: [ParsedEnglishToken]
    let modifierTokens: [ParsedEnglishToken]
    let warnings: [String]
}

struct ParsedEnglishToken {
    let raw: String
    let normalized: String
    let type: ParsedEnglishTokenType
    let isProperNameCandidate: Bool

    var rawLowercased: String {
        self.raw.lowercased()
    }
}

enum ParsedEnglishTokenType {
    case word
    case punctuation
}

private extension GrammarRulesData {
    static let empty = GrammarRulesData(
        metadata: TranslationAssetMetadata(
            id: "empty-parser-grammar",
            sourceID: "internal_heuristics",
            sourceWork: "Runatal tokenizer",
            citations: ["Parsing without semantic mappings"],
            historicalStage: .modernEnglish,
            inventory: .readableParaphrase,
            licenseNote: "Project-authored parsing rules",
        ),
        removableWords: [],
        pronounFeatures: [:],
        governedPrepositions: [:],
        prepositionMap: [:],
        interrogatives: [],
        pronounMap: [:],
        auxiliaryMap: [:],
        negationMap: [:],
        multiwordExpressions: [],
        imperativeHints: [],
        englishFunctionWords: [],
    )
}

private extension Array {
    func safeSlice(from startIndex: Int, to endExclusive: Int) -> [Element] {
        guard !isEmpty, startIndex < count, startIndex < endExclusive else { return [] }
        return Array(self[Swift.max(0, startIndex) ..< Swift.min(count, endExclusive)])
    }
}
