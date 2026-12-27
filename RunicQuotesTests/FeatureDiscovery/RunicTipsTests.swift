//
//  RunicTipsTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

@testable import RunicQuotes
import SwiftUI
import Testing
import TipKit

@MainActor
@Suite(.serialized, .tags(.utility))
struct RunicTipsTests {
    @Test
    func eachDiscoveryStepHasDistinctGuidanceAndLimitsRepeatPresentations() {
        var identifiers = Set<String>()
        func check(_ tip: any Tip, _ title: Text, _ ruleCount: Int) {
            #expect(identifiers.insert(tip.id).inserted)
            #expect(tip.title == title)
            #expect(tip.message != nil)
            #expect(tip.image != nil)
            #expect(tip.rules.count == ruleCount)
            #expect(tip.options.contains { $0 is Tips.MaxDisplayCount })
        }

        check(HomeNextQuoteTip(), Text("Read another passage"), 2)
        check(HomeSaveQuoteTip(), Text("Saved passages"), 3)
        check(CollectionsHomeStreamTip(), Text("Read from a collection"), 1)
        check(SearchCollectionFilterTip(), Text("Filter the library"), 1)
        check(TranslationMethodTip(), Text("Choose a method"), 1)
        check(SettingsTypographyPresetTip(), Text("Script and typeface"), 1)
        check(SettingsWidgetConfigurationTip(), Text("Widget appearance"), 2)
    }
}
