//
//  ReadingPresentationTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    @testable import RunicQuotes
    import SwiftData
    import SwiftUI
    import Testing
    import UIKit

    @MainActor
    @Suite(.serialized, .tags(.viewModel))
    struct ReadingPresentationTests {
        let palette = AppThemePalette.themed(.obsidian, for: .dark)

        @Test
        func previewContainsASingleTransliteratedPassage() throws {
            let container = QuoteViewPreviewFactory.sampleContainer()
            let records = try container.mainContext.fetch(FetchDescriptor<Quote>())
            #expect(records.count == 1)
            let record = try #require(records.first)
            #expect(record.author == "J.R.R. Tolkien")
            #expect(record.textLatin == "Not all those who wander are lost.")
            #expect(record.runicElder?.hasPrefix("ᚾᛟᛏ") == true)
        }

        @Test
        func accuracyGuideUsesTheOriginalAlphabetByDefault() {
            #expect(TranslationAccuracyContextView().script == .elder)
            #expect(TranslationAccuracyContextView(script: .cirth).script == .cirth)
        }

        @Test
        func noSourcesIsExplicit() async {
            let host = await CoverageHost(TranslationSourceList(provenance: []))
            defer { host.close() }
            #expect(await host.shows("No sources were recorded for this result."))
        }

        @Test
        func unavailableRunesStillAllowReadingBothForms() async throws {
            let result = TestSupport.makeTranslationResult(normalizedForm: "ulfr", diplomaticForm: "ulfrR")
            let state = QuoteUiState(isRunicRenderingAvailable: false, currentTranslation: result)
            let host = await CoverageHost(QuoteCardSectionView(state: state, palette: palette))
            defer { host.close() }
            try #require(await host.shows("Runic rendering unavailable"))
            #expect(!host.contains("ulfr"))
            try #require(host.tap("Show reading"))
            #expect(await host.shows("ulfr"))
            #expect(host.contains("ulfrR"))
            #expect(host.tap("Hide reading"))
            #expect(await TestSupport.eventually { !host.contains("ulfrR") })
        }

        @Test
        func strictFailureIncludesTheReasonAndTheSuggestedRecovery() async {
            let state = TranslationUiState(translationMode: .translate, selectedFidelity: .strict, resolutionStatus: .unavailable, errorMessage: "Unknown verb")
            let host = await CoverageHost(TranslationResultSectionView(state: state, palette: palette, saveAction: {}, openSourcesAction: {}, transliterateAction: {}))
            defer { host.close() }
            #expect(await host.shows("Unknown verb"))
            #expect(host.contains("Try Readable or Decorative to allow approximated output."))
            #expect(!host.contains("Copy"))
        }
    }

    extension ReadingPresentationTests {
        @Test
        func missingGlyphsOfferNoUnrelatedRune() async {
            let host = await CoverageHost(PassageRunesView(state: QuoteUiState(runicText: "???"), palette: palette))
            defer { host.close() }
            #expect(await host.shows("No catalogued runes"))
            #expect(host.contains("Done"))
        }

        @Test
        func readingAndSavedAssessmentPresentTheirOwnSources() async throws {
            let source = TranslationProvenanceEntry(
                sourceID: "zoega-1910", referenceID: "entry-1", label: "Zoega", role: "Lexicon", license: "Public domain",
                sourceWork: "A Concise Dictionary of Old Icelandic", licenseNote: nil, attestationStatus: .attested,
                lemmaAuthorityID: "zoega-1", grammaticalClass: "noun", historicalStage: "Old Norse",
                regressionID: "wolf-1", detail: nil, url: nil,
            )
            let result = TestSupport.makeTranslationResult(provenance: [source])
            let reading = await CoverageHost(QuoteCardSectionView(state: QuoteUiState(currentTranslation: result), palette: palette))
            defer { reading.close() }
            try #require(await reading.shows("Rendering sources"))
            try #require(reading.tap("Rendering sources"))
            #expect(await TestSupport.eventually { reading.presented != nil })
            let saved = await CoverageHost(SavedAssessmentSourcesButton(artifact: result))
            defer { saved.close() }
            try #require(await saved.shows("Saved assessment & sources"))
            try #require(saved.tap("Saved assessment & sources"))
            #expect(await TestSupport.eventually { saved.presented != nil })
            let detail = await CoverageHost(TranslationSourceList(provenance: [source]))
            defer { detail.close() }
            try #require(await detail.shows("Source details for Zoega"))
            try #require(detail.tap("Source details for Zoega"))
            for value in ["ATTESTED", "noun", "Old Norse", "zoega-1", "wolf-1"] {
                #expect(await detail.shows(value))
            }
        }

        @Test
        func fontSelectionCommitsOnlyChanges() async throws {
            var current = RunicFont.noto
            var changes = [RunicFont]()
            let font = Binding(get: { current }, set: { current = $0; changes.append($0) })
            let host = await CoverageHost(FontSelector(selectedFont: font, availableFonts: [.noto, .babelstone]))
            defer { host.close() }
            try #require(await host.shows("Noto Sans"))
            try #require(host.tap("Noto Sans"))
            #expect(changes.isEmpty)
            try #require(host.tap("BabelStone"))
            #expect(changes == [.babelstone])
        }

        @Test
        func failedOnboardingSaveKeepsTheOriginalSelection() async throws {
            let repository = TestPreferencesRepository()
            repository.saveResult = .failure(TestError(message: "Failed"))
            var completed = false
            let host = await CoverageHost(OnboardingView { completed = true }.environment(\.userPreferencesRepository, repository))
            defer { host.close() }
            try #require(await host.shows("Younger Futhark script"))
            try #require(host.tap("Younger Futhark script"))
            #expect(await TestSupport.eventually { host.alert?.title == "Could not save your script" })
            #expect(!completed)
            #expect(try repository.snapshot().selectedScript == .elder)
        }

        #if targetEnvironment(simulator)
            @Test
            func copyingCirthConfirmsTheActionTemporarilyAndPreservesTheExactText() async throws {
                let output = "\u{E080}\u{E081}"
                let state = TranslationUiState(selectedScript: .cirth, selectedFont: .cirth, translationMode: .transliterate, outputText: output)
                let host = await CoverageHost(TranslationResultSectionView(state: state, palette: palette, saveAction: {}, openSourcesAction: {}, transliterateAction: {}))
                defer { host.close() }
                try #require(await host.shows("Cirth is a fictional script. Copied runes use private-use characters and need a compatible font."))
                try #require(host.tap("Copy"))
                #expect(await host.shows("Copied"))
                #expect(UIPasteboard.general.string == output)
                #expect(await TestSupport.eventually(timeout: .seconds(5)) { host.contains("Copy") && !host.contains("Copied") })
            }
        #endif

        @Test
        func onlyTheSelectedMethodGainsAnOutlineWhenColorIsInsufficient() throws {
            func image(selected: Bool, differentiate: Bool) throws -> Data {
                let control = Color.white.frame(width: 160, height: 44).overlay {
                    TranslationModeOutline(selected: selected, differentiateWithoutColor: differentiate, color: .black)
                }
                return try #require(ImageRenderer(content: control).uiImage?.pngData())
            }
            let plain = try image(selected: false, differentiate: false)
            #expect(try image(selected: false, differentiate: true) == plain)
            #expect(try image(selected: true, differentiate: false) == plain)
            #expect(try image(selected: true, differentiate: true) != plain)
        }

        @Test
        func composerExplainsExcessCharactersAtLargeTextSizes() async {
            let host = await CoverageHost(LongComposer().dynamicTypeSize(.accessibility1))
            defer { host.close() }
            #expect(await host.shows("3 characters over the limit"))
        }

        private struct LongComposer: View {
            @FocusState private var focused: Bool
            var body: some View {
                let text = String(repeating: "a", count: AppConstants.maxTranslationInputLength + 3)
                TranslationComposerSectionView(
                    state: TranslationUiState(inputText: text), palette: .themed(.obsidian, for: .light),
                    tipRefreshID: UUID(), modeBinding: .constant(.translate), fidelityBinding: .constant(.strict),
                    youngerVariantBinding: .constant(.default), inputBinding: .constant(text),
                    scriptBinding: .constant(.elder), makeDefault: {}, isInputFocused: self.$focused, clearAction: {},
                )
            }
        }
    }

#endif
