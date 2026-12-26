//
//  RunicTransliterator.swift
//  RunicQuotes
//
//  Created by Claude on 30.09.25.
//

import Foundation

/// Converts modern Latin spelling to runes and reports characters outside the supported spelling inventory.
enum RunicTransliterator {
    private struct Alphabet {
        let letters: [Character: String]
        let sequences: [Character: [(spelling: String, glyph: String)]]
        let outputGraphs: Set<Character>

        init(_ letters: [Character: String], _ digraphs: [String: String]) {
            self.letters = letters
            var sequences: [Character: [(spelling: String, glyph: String)]] = [:]
            for (spelling, glyph) in digraphs.sorted(by: { $0.key.count > $1.key.count }) {
                if let initial = spelling.first {
                    sequences[initial, default: []].append((spelling, glyph))
                }
            }
            self.sequences = sequences
            self.outputGraphs = Set(letters.values.joined()).union(digraphs.values.joined())
        }
    }

    private static let elder = Alphabet(elderFutharkMap, elderFutharkDigraphs)
    private static let younger = Alphabet(youngerFutharkMap, youngerFutharkDigraphs)
    private static let cirth = Alphabet(cirthMap, cirthDigraphs)
    private static let foldingLocale = Locale(identifier: "en_US_POSIX")

    static func transliterate(_ text: String, to script: RunicScript) -> RunicTransliterationResult {
        let alphabet: Alphabet = switch script {
        case .elder: self.elder
        case .younger: self.younger
        case .cirth: self.cirth
        }
        var normalized = ""
        normalized.reserveCapacity(text.utf8.count)
        for character in text {
            if let ascii = character.asciiValue {
                if (65 ... 90).contains(ascii) {
                    normalized.unicodeScalars.append(UnicodeScalar(ascii + 32))
                } else {
                    normalized.append(character)
                }
            } else {
                normalized.append(self.normalizeLatin(character, script: script))
            }
        }
        var remaining = normalized[...]
        var output = ""
        output.reserveCapacity(normalized.utf8.count)
        var unresolved: [String] = []
        var seen = Set<Character>()
        while let character = remaining.first {
            if let sequence = alphabet.sequences[character]?.first(where: { remaining.hasPrefix($0.spelling) }) {
                output.append(sequence.glyph)
                remaining.removeFirst(sequence.spelling.count)
                continue
            }
            if let glyphs = alphabet.letters[character] {
                output.append(glyphs)
            } else {
                output.append(character)
                let literal = character.isWhitespace || character.isPunctuation || character.isNumber || alphabet.outputGraphs.contains(character)
                if !literal, seen.insert(character).inserted {
                    unresolved.append(String(character))
                }
            }
            remaining.removeFirst()
        }
        return RunicTransliterationResult(glyphOutput: output, unresolvedCharacters: unresolved)
    }

    private static func normalizeLatin(_ character: Character, script: RunicScript) -> String {
        guard character.isLetter, let scalar = character.unicodeScalars.first else { return String(character) }
        let codePoint = scalar.value
        let isLatin = (0x0041 ... 0x007A).contains(codePoint) || (0x00C0 ... 0x024F).contains(codePoint) || (0x1E00 ... 0x1EFF).contains(codePoint)
        guard isLatin else { return String(character) }
        let lower = String(character).lowercased()
        switch lower {
        case "þ": return "th"
        case "ð": return script == .cirth ? "dh" : "th"
        case "æ": return "ae"
        case "œ": return "oe"
        case "ø": return "o"
        case "ß": return "ss"
        case "ł": return "l"
        case "đ": return "d"
        case "ı": return "i"
        default:
            return lower.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: self.foldingLocale)
        }
    }
}
