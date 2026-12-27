//
//  CoreModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.tags(.model))
struct RunicScriptTests {
    @Test
    func casesExposeDisplayNamesAndRanges() {
        #expect(RunicScript.allCases.count == 3)
        #expect(RunicScript.elder.id == RunicScript.elder.rawValue)
        #expect(RunicScript.younger.unicodeRange == 0x16A0 ... 0x16EA)
        #expect(RunicScript.cirth.unicodeRange == nil)
        #expect(RunicScript.cirth.description.contains("Tolkien"))
    }
}

@Suite(.tags(.model))
struct RunicFontAndPresetTests {
    @Test
    func runicFontCompatibilityAndMetadata() {
        #expect(RunicFont.noto.fileName == "NotoSansRunic-Regular.ttf")
        #expect(RunicFont.babelstone.isCompatible(with: .elder))
        #expect(!RunicFont.noto.isCompatible(with: .cirth))
        #expect(RunicFont.cirth.displayName == "Angerthas")
    }

    @Test
    func readingPresetsMapToExpectedScriptAndFont() {
        #expect(ReadingPreset.elderScholar.script == .elder)
        #expect(ReadingPreset.youngerCarved.font == .babelstone)
        #expect(ReadingPreset.cirthLore.previewLatinText == "Stars guard the hidden road.")
    }

    @Test
    func appThemeAndWidgetEnumsExposeDescriptions() {
        #expect(AppTheme.obsidian.description == "Pine ink and a terracotta sun")
        #expect(AppTheme.parchment.description == "Warm ivory and burnt sienna")
        #expect(AppTheme.nordicDawn.description == "Blue slate and sea glass")
        #expect(AppTheme.nordicDawn.displayName == "Nordic Dawn")
        #expect(WidgetMode.daily.description.contains("Same quote"))
        #expect(WidgetStyle.translationFirst.description.contains("Latin translation"))
    }
}

@Suite(.tags(.model))
struct UserPreferencesSnapshotTests {
    @Test
    func toggleSavedQuoteTracksMembership() {
        var snapshot = UserPreferencesSnapshot()
        let quoteID = UUID()

        #expect(!snapshot.isQuoteSaved(quoteID))
        let firstToggle = snapshot.toggleSavedQuote(quoteID)
        #expect(firstToggle)
        #expect(snapshot.isQuoteSaved(quoteID))
        let secondToggle = snapshot.toggleSavedQuote(quoteID)
        #expect(secondToggle == false)
        #expect(!snapshot.isQuoteSaved(quoteID))
    }

    @Test
    func installedPackMembershipReflectsPersistedState() {
        var snapshot = UserPreferencesSnapshot()
        #expect(!snapshot.isPackInstalled("havamal"))
        snapshot.installedPackIDs = ["havamal"]
        #expect(snapshot.isPackInstalled("havamal"))
        #expect(!snapshot.isPackInstalled("meditations"))
    }

}

@Suite(.tags(.model))
struct RunicTextBundleTests {
    @Test
    func returnsTextForRequestedScript() {
        let bundle = RunicTextBundle(elder: "elder", younger: "younger", cirth: "cirth")

        #expect(bundle.text(for: .elder) == "elder")
        #expect(bundle.text(for: .younger) == "younger")
        #expect(bundle.text(for: .cirth) == "cirth")
    }
}

@Suite(.tags(.model))
struct QuoteRecordTests {
    @Test
    func runicTextReturnsRequestedVariant() {
        let record = TestSupport.makeQuoteRecord(
            runicElder: "elder",
            runicYounger: "younger",
            runicCirth: "cirth",
        )

        #expect(record.runicText(for: .elder) == "elder")
        #expect(record.runicText(for: .younger) == "younger")
        #expect(record.runicText(for: .cirth) == "cirth")
    }

    @Test
    func quoteRecordPreservesArchiveFlagsAndUserSource() {
        let deletedAt = Date(timeIntervalSince1970: 42)
        let record = TestSupport.makeQuoteRecord(
            source: "Saga",
            isHidden: true,
            isDeleted: true,
            deletedAt: deletedAt,
            isUserGenerated: true,
        )

        #expect(record.source == "Saga")
        #expect(record.isHidden)
        #expect(record.isDeleted)
        #expect(record.deletedAt == deletedAt)
        #expect(record.isUserGenerated)
    }
}

@Suite(.tags(.model))
struct QuoteDataTests {
    @Test
    func runicTextFallsBackToLatinWhenMissing() {
        let data = QuoteData(
            id: UUID(),
            textLatin: "Fortune favors the bold",
            author: "Virgil",
            runicElder: nil,
            runicYounger: "younger",
            runicCirth: nil,
        )

        #expect(data.runicRendering(for: .elder).text == RunicTransliterator.transliterate(data.textLatin, to: .elder).glyphOutput)
        #expect(data.runicRendering(for: .younger).text == "younger")
        #expect(data.runicRendering(for: .cirth).text == RunicTransliterator.transliterate(data.textLatin, to: .cirth).glyphOutput)
    }

    @Test
    func samplesProvidePreviewCoverage() {
        #expect(!QuoteData.sample.textLatin.isEmpty)
        #expect(QuoteData.samples.count >= 3)
    }
}

extension RunicFontAndPresetTests {
    @Test(arguments: [
        (ReadingPreset.elderScholar, RunicScript.elder, RunicFont.noto, "NotoSansRunic-Regular.ttf"),
        (.youngerCarved, .younger, .babelstone, "BabelStoneRunic.ttf"),
        (.cirthLore, .cirth, .cirth, "RunatalCirth-Regular.ttf"),
    ])
    func readingPresetsSelectCompatibleFontsAndRenderableSamples(
        preset: ReadingPreset, script: RunicScript, font: RunicFont, fileName: String,
    ) {
        #expect(preset.script == script)
        #expect(preset.font == font)
        #expect(font.fileName == fileName)
        #expect(font.isCompatible(with: script))
        #expect(!RunicTransliterator.transliterate(preset.previewLatinText, to: script).glyphOutput.isEmpty)
    }

    @Test(arguments: RunicScript.allCases)
    func privateUseAndUnicodeFontsAreNeverInterchanged(script: RunicScript) {
        let compatible = RunicFont.allCases.filter { $0.isCompatible(with: script) }
        let expected: [RunicFont] = script == .cirth ? [.cirth] : [.noto, .babelstone]
        #expect(compatible == expected)
        #expect(compatible.contains(RunicFontConfiguration.recommendedFont(for: script)))
        #expect((script.unicodeRange == nil) == (script == .cirth))
    }
}

extension QuoteRecordTests {
    @Test
    func onlyUneditedQuotesWithCatalogProvenanceArePublic() {
        let quote = Quote(textLatin: "A passage", author: "Reader")
        #expect(quote.isPersonal)
        quote.builtInID = "catalog-entry"
        #expect(!quote.isPersonal)
        quote.isUserGenerated = true
        #expect(quote.isPersonal)
        quote.builtInID = nil
        #expect(quote.isPersonal)
    }

    @Test
    func repairingUnknownCollectionPreservesEachStoredReading() {
        let quote = Quote(textLatin: "A passage", author: "Reader")
        quote.collectionRaw = "obsolete"
        #expect(quote.collection == .motivation)
        for script in RunicScript.allCases {
            #expect(quote.runicText(for: script) == nil)
            quote.setRunicText(script.rawValue, for: script)
        }
        quote.collection = .tolkien
        let record = QuoteRecord(from: quote)
        for script in RunicScript.allCases {
            #expect(quote.runicText(for: script) == script.rawValue)
            #expect(record.runicText(for: script) == script.rawValue)
        }
        #expect(QuoteCollection.allCases.filter { $0.contains(record) } == [.all, .tolkien])
    }
}

extension UserPreferencesSnapshotTests {
    @Test
    func malformedLegacyValuesUsePrivateDefaultsAndKeepValidLibraryEntries() {
        let preferences = UserPreferences()
        preferences.selectedScriptRaw = "unknown"
        preferences.selectedFontRaw = "unknown"
        preferences.selectedThemeRaw = "unknown"
        preferences.selectedCollectionRaw = "unknown"
        preferences.widgetModeRaw = "unknown"
        preferences.widgetStyleRaw = "unknown"
        preferences.widgetDecorativeGlyphsEnabledRaw = nil
        preferences.lastUsedPresetRaw = "retired"
        preferences.dailyReminderHourRaw = 24
        preferences.dailyReminderMinuteRaw = -1
        let saved = UUID()
        preferences.savedQuoteIDsRaw = "broken,\(saved),,\(saved)"
        preferences.installedPackIDsRaw = "sagas,,sagas,poems"
        var expected = UserPreferencesSnapshot()
        expected.savedQuoteIDs = [saved]
        expected.installedPackIDs = ["sagas", "poems"]
        #expect(UserPreferencesSnapshot(from: preferences) == expected)
        #expect(preferences.isPackInstalled("sagas"))
        #expect(preferences.isQuoteSaved(saved))
        #expect(!preferences.toggleSavedQuote(saved))
        #expect(preferences.savedQuoteIDsRaw == "")
        #expect(preferences.toggleSavedQuote(saved))
        #expect(preferences.savedQuoteIDsRaw == saved.uuidString)
    }

    @Test(arguments: [(-1, 0), (24, 0), (0, -1), (23, 60)])
    func invalidReminderTimeRejectsInsteadOfWrapping(hour: Int, minute: Int) {
        #expect(throws: DailyReminderError.invalidTime) {
            try DailyReminderTime(hour: hour, minute: minute)
        }
    }
}

@Suite(.tags(.model))
struct ReadingMetadataTests {
    @Test
    func settingsOptionsHaveDistinctIdentitiesAndExplanations() {
        let themes = AppTheme.allCases
        #expect(themes.map(\.id) == themes.map(\.rawValue))
        let styles = WidgetStyle.allCases
        #expect(styles.map(\.id) == styles.map(\.displayName))
        #expect(Set(styles.map(\.description)).count == styles.count)
        #expect(WidgetMode.random.description.contains("refresh"))
        let fonts = RunicFont.allCases
        #expect(fonts.map(\.id) == fonts.map(\.rawValue))
        #expect(Set(fonts.map(\.displayName)).count == fonts.count)
        #expect(Set(fonts.map(\.description)).count == fonts.count)
        let presets = ReadingPreset.allCases
        #expect(presets.map(\.id) == presets.map(\.displayName))
        #expect(Set(presets.map(\.description)).count == presets.count)
        #expect(Set(RunicScript.allCases.map(\.description)).count == RunicScript.allCases.count)
    }

    @Test
    func collectionCardsDistinguishEachFilterAndUseRunicGlyphs() {
        let collections = QuoteCollection.allCases
        #expect(Set(collections.map(\.subtitle)).count == collections.count)
        #expect(Set(collections.map(\.systemImage)).count == collections.count)
        #expect(Set(collections.map(\.heroLatinText)).count == collections.count)
        #expect(Set(collections.map(\.heroRunicText)).count == collections.count)
        for collection in collections {
            #expect(!collection.heroRunicText.isEmpty)
            #expect(collection.heroRunicText.unicodeScalars.allSatisfy { (0x16A0 ... 0x16FF).contains($0.value) })
        }
    }

    @Test
    func referenceHeadersMatchActualCountsAndMarkFictionalNames() throws {
        let evidence = RuneNameEvidence.allCases
        #expect(evidence.map(\.id) == evidence.map(\.rawValue))
        #expect(Set(evidence.map(\.displayName)).count == evidence.count)
        for script in RunicScript.allCases {
            let runes = RuneInfo.runes(for: script)
            let title = RuneInfo.subtitle(for: script)
            #expect(title.hasPrefix("\(runes.count) "))
            #expect(title.contains("fictional") == (script == .cirth))
            let rune = try #require(runes.first)
            #expect(Set(rune.referenceSources.map(\.id)).count == rune.referenceSources.count)
        }
        #expect(RuneInfo.sample.script == .elder)
    }

    @Test
    func previewContentCoversTheRealCollectionsAndUsesPrivateDefaults() {
        #expect(Set(Quote.samples.map(\.collection)) == Set(QuoteCollection.allCases.filter { $0 != .all }))
        #expect(Quote.samples.contains { $0.textLatin == Quote.sample.textLatin })
        #expect(UserPreferencesSnapshot(from: .sample) == UserPreferencesSnapshot())
        let pack = QuotePack.sample
        let renamed = QuotePack(id: pack.id, title: "New title", subtitle: "", description: "", runicGlyph: pack.runicGlyph, quotes: pack.quotes)
        #expect(pack == renamed)
        #expect(Set([pack, renamed]).count == 1)
    }

    @Test
    func presentationsKeepDistinctDisclosureLabelsWhenShared() {
        let sources = RunicPresentationSource.allCases
        #expect(sources.map(\.id) == sources.map(\.rawValue))
        #expect(Set(sources.map(\.disclosureTitle)).count == sources.count)
        #expect(Set(sources.map(\.shareDisclosureTitle)).count == sources.count)
        #expect(RunicPresentationSource.liveTransliteration.shareDisclosureTitle.contains("fallback"))
        #expect(RunicPresentationSource.mixedAdaptation.shareDisclosureTitle.contains("Partial"))
    }
}
