//
//  RunicTips.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI
import TipKit

enum FeatureDiscoveryState {
    @Parameter static var hasCompletedOnboarding: Bool = false
    @Parameter static var homeQuoteReady: Bool = false
}

enum FeatureDiscoveryEvents {
    static let homeAdvancedQuote = Tips.Event(id: "feature-discovery.home.advanced-quote")
    static let homeSavedQuote = Tips.Event(id: "feature-discovery.home.saved-quote")
    static let collectionsSelectedCollection = Tips.Event(id: "feature-discovery.collections.selected-collection")
    static let searchSelectedCollectionFilter = Tips.Event(id: "feature-discovery.search.selected-filter")
    static let translationAdjustedMethod = Tips.Event(id: "feature-discovery.translation.adjusted-method")
    static let settingsAppliedPreset = Tips.Event(id: "feature-discovery.settings.applied-preset")
    static let settingsAdjustedWidget = Tips.Event(id: "feature-discovery.settings.adjusted-widget")
}

struct HomeNextQuoteTip: Tip {
    var title: Text {
        Text("Read another passage")
    }

    var message: Text? {
        Text("Choose Next to see another passage in the same script.")
    }

    var image: Image? {
        Image(systemName: "arrow.right")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryState.$hasCompletedOnboarding) { hasCompletedOnboarding in
            hasCompletedOnboarding
        }

        #Rule(FeatureDiscoveryEvents.homeAdvancedQuote) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.IgnoresDisplayFrequency(true)
        Tips.MaxDisplayCount(1)
    }
}

struct HomeSaveQuoteTip: Tip {
    var title: Text {
        Text("Saved passages")
    }

    var message: Text? {
        Text("Find your bookmarks in Library under Saved.")
    }

    var image: Image? {
        Image(systemName: "bookmark")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryState.$hasCompletedOnboarding) { hasCompletedOnboarding in
            hasCompletedOnboarding
        }

        #Rule(FeatureDiscoveryEvents.homeAdvancedQuote) {
            $0.donations.count > 0
        }

        #Rule(FeatureDiscoveryEvents.homeSavedQuote) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.IgnoresDisplayFrequency(true)
        Tips.MaxDisplayCount(1)
    }
}

struct CollectionsHomeStreamTip: Tip {
    var title: Text {
        Text("Read from a collection")
    }

    var message: Text? {
        Text("Open a collection and choose Read collection to use it in Read.")
    }

    var image: Image? {
        Image(systemName: "square.grid.2x2")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryEvents.collectionsSelectedCollection) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

struct SearchCollectionFilterTip: Tip {
    var title: Text {
        Text("Filter the library")
    }

    var message: Text? {
        Text("Use the Collection menu to narrow your results.")
    }

    var image: Image? {
        Image(systemName: "line.3.horizontal.decrease.circle")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryEvents.searchSelectedCollectionFilter) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

struct TranslationMethodTip: Tip {
    var title: Text {
        Text("Choose a method")
    }

    var message: Text? {
        Text("Transliterate changes the letters. Translate looks for historical evidence.")
    }

    var image: Image? {
        Image(systemName: "character.cursor.ibeam")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryEvents.translationAdjustedMethod) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

struct SettingsTypographyPresetTip: Tip {
    var title: Text {
        Text("Script and typeface")
    }

    var message: Text? {
        Text("Choose a pairing to change both settings at once.")
    }

    var image: Image? {
        Image(systemName: "textformat.alt")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryEvents.settingsAppliedPreset) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

struct SettingsWidgetConfigurationTip: Tip {
    var title: Text {
        Text("Widget appearance")
    }

    var message: Text? {
        Text("Choose what appears with the runes on your Home Screen.")
    }

    var image: Image? {
        Image(systemName: "rectangle.on.rectangle")
    }

    var rules: [Rule] {
        #Rule(FeatureDiscoveryEvents.settingsAppliedPreset) {
            $0.donations.count > 0
        }

        #Rule(FeatureDiscoveryEvents.settingsAdjustedWidget) {
            $0.donations.count == 0
        }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}
