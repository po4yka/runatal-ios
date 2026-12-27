//
//  CoreUtilityTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import SwiftUI
import Testing

@Suite(.tags(.utility))
struct AppConstantsTests {
    @Test
    func dailyQuoteIndexIsDeterministicAndBounded() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let first = AppConstants.dailyQuoteIndex(for: date, totalQuotes: 50)
        let second = AppConstants.dailyQuoteIndex(for: date, totalQuotes: 50)

        #expect(first == second)
        #expect(first >= 0)
        #expect(first < 50)
    }

    @Test
    func dailyQuoteIndexReturnsZeroWhenNoQuotesAvailable() {
        #expect(AppConstants.dailyQuoteIndex(for: .now, totalQuotes: 0) == 0)
    }
}

@Suite(.tags(.utility))
struct RunicFontConfigurationTests {
    @Test
    func fontNameUsesFallbackForUnsupportedPairing() {
        #expect(RunicFontConfiguration.fontName(for: .elder, font: .noto) == "Noto Sans Runic")
        #expect(RunicFontConfiguration.fontName(for: .elder, font: .cirth) == "Noto Sans Runic")
        #expect(RunicFontConfiguration.fontName(for: .cirth, font: .noto) == "RunatalCirth-Regular")
        #expect(RunicFontConfiguration.fontName(for: .younger, font: .babelstone) == "BabelStone Runic")
    }

    @Test
    func recommendedFontAndSupportMirrorScriptCompatibility() {
        #expect(RunicFontConfiguration.recommendedFont(for: .younger) == .noto)
        #expect(RunicFontConfiguration.recommendedFont(for: .cirth) == .cirth)
        #expect(RunicFontConfiguration.supports(font: .babelstone, script: .elder))
        #expect(!RunicFontConfiguration.supports(font: .noto, script: .cirth))
    }
}

@Suite(.tags(.utility))
struct StringSearchTests {
    @Test
    func matchesSearchQueryUsesLocalizedSearch() {
        #expect("Fortune favors the bold".matchesSearchQuery("fortune"))
        #expect(!"Fortune favors the bold".matchesSearchQuery("tolkien"))
    }
}

@MainActor
@Suite(.tags(.utility))
struct ReaderGlyphInventoryTests {
    @Test
    func inspectorListsEachRecognizedGlyphOnceInReadingOrder() {
        for script in RunicScript.allCases {
            let catalog = RuneInfo.runes(for: script)
            let sample = Array(catalog.prefix(3).reversed())
            let text = sample.map(\.glyph).joined(separator: " ") + (sample.last?.glyph ?? "")
            #expect(!text.isEmpty)
            #expect(RuneInfo.inPassage(text, script: script).map(\.id) == sample.map(\.id))
            #expect(RuneInfo.inPassage("…", script: script).isEmpty)
        }
    }
}

@Suite(.tags(.utility))
struct ReadingContrastTests {
    @Test(arguments: AppTheme.allCases, [ColorScheme.light, .dark])
    func readingTextMeetsMinimumContrast(theme: AppTheme, scheme: ColorScheme) {
        let palette = AppThemePalette.themed(theme, for: scheme)
        for surface in [palette.background, palette.groupedBG] {
            for ink in [palette.textPrimary, palette.textSecondary, palette.accent, palette.error] {
                let foreground = self.luminance(ink)
                let background = self.luminance(surface)
                let ratio = (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05)
                #expect(ratio >= 4.5, "Insufficient contrast for \(ink) on \(surface)")
            }
        }
    }

    @Test(arguments: AppTheme.allCases)
    func defaultPaletteUsesTheDarkReadingColors(theme: AppTheme) {
        let expected = AppThemePalette.themed(theme, for: .dark)
        let palette = theme.palette
        #expect(palette.background == expected.background)
        #expect(palette.groupedBG == expected.groupedBG)
        #expect(palette.textPrimary == expected.textPrimary)
        #expect(palette.textSecondary == expected.textSecondary)
        #expect(palette.accent == expected.accent)
        #expect(palette.error == expected.error)
        #expect(palette.separator == expected.separator)
    }

    @Test
    func glassOpacityPreservesTheInkColorAndScalesItsAlpha() {
        let levels: [(GlassOpacity, Double)] = [
            (.full, 1.0), (.veryHigh, 0.9), (.high, 0.8), (.mediumHigh, 0.7), (.medium, 0.6),
            (.mediumLow, 0.5), (.low, 0.4), (.veryLow, 0.3), (.minimal, 0.2), (.faint, 0.1), (.barely, 0.05),
        ]
        let environment = EnvironmentValues()
        let ink = Color.midGray1.opacity(0.5)
        let original = ink.resolve(in: environment)
        for (level, alpha) in levels {
            let result = ink.withGlassOpacity(level).resolve(in: environment)
            #expect(level.value == alpha)
            #expect(abs(result.opacity - Float(alpha) * 0.5) < 0.001)
            #expect(abs(result.linearRed - original.linearRed) < 0.001)
            #expect(abs(result.linearGreen - original.linearGreen) < 0.001)
            #expect(abs(result.linearBlue - original.linearBlue) < 0.001)
        }
    }

    private func luminance(_ color: Color) -> Float {
        let rgb = color.resolve(in: EnvironmentValues())
        return 0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue
    }
}

@Suite(.tags(.model))
struct YoungerGlyphLookupTests {
    @Test
    func bothFormsKeepTheirOwnCodePointsAndFirstOccurrenceOrder() {
        for glyphs in ["ᚠᚢᚦᚭᚱᚴᚽᚿᛁᛆᛌᛐᛓᛙᛚᛧ", "ᚠᚢᚦᚬᚱᚴᚼᚾᛁᛅᛋᛏᛒᛘᛚᛦ"] {
            let runes = RuneInfo.inPassage(glyphs + glyphs, script: .younger)
            #expect(runes.count == 16)
            #expect(runes.map(\.glyph).joined() == glyphs)
            for rune in runes {
                #expect(RuneInfo.exactGlyph(rune.codePointLabel, script: .younger)?.glyph == rune.glyph)
            }
        }
        #expect(RuneInfo.exactGlyph("16C6", script: .younger)?.glyph == "ᛆ")
        #expect(RuneInfo.inPassage("ᛅᛆᛅ", script: .younger).map(\.glyph) == ["ᛅ", "ᛆ"])
    }
}

@Suite(.tags(.utility))
struct UserFacingErrorTests {
    @Test
    func systemMessagesAndUnderlyingPathsStayPrivate() {
        let error = CocoaError(.fileWriteOutOfSpace, userInfo: [NSLocalizedDescriptionKey: "/private/library.store"])
        #expect(error.userMessage == "Free up space on your device and try again.")
        #expect(ModelContainerError.failedToCreate(error).userMessage == "The library could not be opened.")
        #expect(QuoteRepositoryError.conflictingEdit.userMessage == QuoteRepositoryError.conflictingEdit.localizedDescription)
    }
}
