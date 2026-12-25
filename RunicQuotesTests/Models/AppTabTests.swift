//
//  AppTabTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

@testable import RunicQuotes
import SwiftUI
import Testing

@Suite(.tags(.model))
struct AppTabTests {
    @Test
    func separatesReadingLibraryWritingAndReference() {
        #expect(AppTab.allCases.map(\.title) == ["Read", "Library", "Studio", "Runes"])
        #expect(AppTab.allCases.map(\.accessibilityID) == ["home_tab", "search_tab", "studio_tab", "runes_tab"])
    }
}
