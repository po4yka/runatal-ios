//
//  HistoricalGlyphInventory.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation

/// Validates generated historical glyphs against the actual supported script.
/// Literal source numbers/symbols may survive, but letters cannot masquerade as runes.
enum HistoricalGlyphInventory {
    private static let elder = Set("ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ")
    private static let shortTwig = Set("ᚠᚢᚦᚭᚱᚴᚽᚿᛁᛆᛌᛐᛓᛙᛚᛧ")
    private static let longBranch = Set("ᚠᚢᚦᚬᚱᚴᚼᚾᛁᛅᛋᛏᛒᛘᛚᛦ")
    private static let cirth = Set((UInt32(0xE080) ... UInt32(0xE0C1)).compactMap { UnicodeScalar($0) }.map { Character(String($0)) })

    static func unsupportedGlyphs(in result: TranslationResult, request: TranslationRequest) -> [String] {
        self.unsupportedGlyphs(in: [result.glyphOutput] + result.tokenBreakdown.map(\.glyphToken), sourceText: request.sourceText, script: request.script, variant: request.youngerVariant)
    }

    static func unsupportedGlyphs(in text: String, sourceText: String, script: RunicScript, variant: YoungerFutharkVariant) -> [String] {
        self.unsupportedGlyphs(in: [text], sourceText: sourceText, script: script, variant: variant)
    }

    private static func unsupportedGlyphs(in outputs: [String], sourceText: String, script: RunicScript, variant: YoungerFutharkVariant) -> [String] {
        let inventory = self.characters(for: script, variant: variant)
        var literals = Set(sourceText.lazy.filter { !$0.isLetter && !$0.isWhitespace && !self.isPrivateUse($0) })
        if sourceText.contains(where: { ["’", "‘", "ʼ"].contains($0) }) {
            literals.insert("'")
        }
        var seen = Set<Character>()
        var unsupported: [String] = []
        for character in outputs.lazy.flatMap({ $0 }) where !inventory.contains(character) && !character.isWhitespace && !literals.contains(character) {
            if seen.insert(character).inserted {
                unsupported.append(String(character))
            }
        }
        return unsupported
    }

    private static func characters(for script: RunicScript, variant: YoungerFutharkVariant) -> Set<Character> {
        switch script {
        case .elder: self.elder
        case .younger: variant == .shortTwig ? self.shortTwig : self.longBranch
        case .cirth: self.cirth
        }
    }

    private static func isPrivateUse(_ character: Character) -> Bool {
        character.unicodeScalars.contains {
            (0xE000 ... 0xF8FF).contains($0.value) || (0xF0000 ... 0xFFFFD).contains($0.value) || (0x100000 ... 0x10FFFD).contains($0.value)
        }
    }
}
