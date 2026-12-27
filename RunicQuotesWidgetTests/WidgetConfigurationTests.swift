//
//  WidgetConfigurationTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import AppIntents
import Foundation
import Testing
import WidgetKit

@Suite(.tags(.widget))
struct WidgetConfigurationTests {
    @Test
    func newWidgetInheritsEveryAppPreference() {
        let intent = RunicQuoteConfigurationIntent()
        #expect(intent.collection.value == nil)
        #expect(intent.script.toRunicScript == nil)
        #expect(intent.mode.toWidgetMode == nil)
        #expect(intent.style.toWidgetStyle == nil)
        #expect(intent.decorativeGlyphs.value == nil)
    }

    @Test
    func widgetOptionsMatchTheAppAndPreserveTheExplicitAllCollection() {
        for script in RunicScript.allCases {
            #expect(ScriptOption(from: script).toRunicScript == script)
        }
        for mode in WidgetMode.allCases {
            #expect(ModeOption(from: mode).toWidgetMode == mode)
        }
        for style in WidgetStyle.allCases {
            #expect(StyleOption(from: style).toWidgetStyle == style)
        }
        #expect(CollectionOption.all.value == .all)
        #expect(CollectionOption.motivation.value == .motivation)
        #expect(CollectionOption.stoic.value == .stoic)
        #expect(CollectionOption.tolkien.value == .tolkien)
        #expect(DecorationOption.enabled.value == true)
        #expect(DecorationOption.disabled.value == false)
    }

    @Test
    func configurationOffersDistinctNamesForAllChoices() {
        #expect(RunicQuoteConfigurationIntent.title.key == "Configure Widget")
        #expect(!RunicQuoteConfigurationIntent.description.descriptionText.key.isEmpty)
        self.checkChoices(ScriptOption.self, title: "Script")
        self.checkChoices(ModeOption.self, title: "Passage")
        self.checkChoices(StyleOption.self, title: "Show first")
        self.checkChoices(CollectionOption.self, title: "Collection")
        self.checkChoices(DecorationOption.self, title: "Show decorative rune")
    }

    @MainActor
    @Test
    func galleryUsesTheReloadIdentifierAndAPublicPreview() {
        let widget = RunicQuoteWidget()
        #expect(widget.kind == AppConstants.widgetKind)
        _ = widget.body
        _ = RunicQuotesWidgetBundle().body
        let entry = RunicQuoteEntry.placeholder()
        #expect(entry.date == entry.snapshot.date)
        #expect(entry.snapshot.status == .preview)
        #expect(entry.snapshot.quote == .sample)
        #expect(entry.snapshot.script == .elder)
        #expect(entry.snapshot.widgetMode == .daily)
        #expect(entry.snapshot.widgetStyle == .runeFirst)
        #expect(entry.snapshot.forDisplay(redactingPersonal: true)?.destination == .openApp)
    }

    private func checkChoices(_ option: (some AppEnum).Type, title: String) {
        let choices = option.caseDisplayRepresentations
        #expect(option.typeDisplayRepresentation.name.key == title)
        #expect(Set(choices.keys) == Set(option.allCases))
        let labels = Set(choices.values.map { $0.title.key })
        #expect(labels.contains("App default"))
        #expect(!labels.contains(""))
        #expect(labels.count == choices.count)
    }
}
