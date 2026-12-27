//
//  LibraryCoverageUITests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import XCTest

@MainActor
final class LibraryCoverageUITests: RunicQuotesUITestCase {
    override var launchesAppInSetUp: Bool { false }

    override var defaultLaunchEnvironment: [String: String] {
        var environment = super.defaultLaunchEnvironment
        environment["UI_TEST_RESET_PERSISTENT_STORE"] = "1"
        return environment
    }

    func testInlineRuneSearchCanClearFromBothTheFieldAndTheEmptyResult() {
        let app = self.makeApplication()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        defer { app.terminate() }
        self.openRunes(in: app)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let fehu = app.descendants(matching: .any)["rune_elder-fehu"]
        let uruz = app.descendants(matching: .any)["rune_elder-uruz"]
        XCTAssertTrue(fehu.waitForExistence(timeout: 5))

        self.tapElement(field)
        field.typeText("Fehu\n")
        XCTAssertTrue(uruz.waitForNonExistence(timeout: 5))
        XCTAssertTrue(fehu.exists)
        self.tapElement(app.buttons["Clear search"])
        XCTAssertTrue(uruz.waitForExistence(timeout: 5))

        self.tapElement(field)
        field.typeText("999\n")
        let reset = app.buttons["rune_clear_empty_search"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertFalse(fehu.exists)
        self.tapElement(reset)
        XCTAssertTrue(fehu.waitForExistence(timeout: 5))
        XCTAssertFalse(reset.exists)
    }

    func testRuneDefaultPersistsAndSourcesCanBeExpanded() {
        let app = self.launchApp()
        self.openRunes(in: app)
        self.selectScript(in: app, identifier: "rune_script_selector", script: "YOUNGER_FUTHARK")
        self.tapElement(app.descendants(matching: .any)["rune_script_selector"])
        let save = app.buttons["Make Younger Futhark the default"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        self.tapElement(save)
        let first = app.descendants(matching: .any)["rune_younger-fe"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        self.tapElement(first)
        let sources = self.findElement(in: app, identifier: "rune_detail_sources", maxSwipes: 3)
        XCTAssertTrue(sources.exists)
        self.tapElement(sources)
        let reference = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Unicode Runic chart (glyph identity)")).firstMatch
        XCTAssertTrue(reference.waitForExistence(timeout: 5))

        let relaunched = self.launchApp(extraEnvironment: ["UI_TEST_RESET_PERSISTENT_STORE": "0"])
        self.openRunes(in: relaunched)
        XCTAssertTrue(relaunched.descendants(matching: .any)["rune_younger-fe"].waitForExistence(timeout: 5))
        let search = relaunched.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        self.tapElement(search)
        search.typeText("16BD\n")
        let twig = relaunched.descendants(matching: .any)["rune_younger-hagall"]
        XCTAssertTrue(twig.waitForExistence(timeout: 5))
        self.tapElement(twig)
        XCTAssertTrue(relaunched.staticTexts["U+16BD"].waitForExistence(timeout: 5))
        self.tapElement(relaunched.buttons["rune_next"])
        XCTAssertTrue(relaunched.staticTexts["U+16BF"].waitForExistence(timeout: 5))
    }

    func testPackSearchRestoresTheCatalogWhenCleared() {
        let app = self.launchApp()
        self.openLibrary(in: app)
        self.tapElement(app.buttons["library_collections_button"])
        self.tapElement(self.findElement(in: app, identifier: "quote_packs_link", maxSwipes: 5))
        let pack = app.descendants(matching: .any)["pack_havamal"]
        XCTAssertTrue(pack.waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        self.tapElement(search)
        search.typeText("zzzzzz")
        XCTAssertTrue(pack.waitForNonExistence(timeout: 5))
        let clear = search.buttons.firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        self.tapElement(clear)
        XCTAssertTrue(pack.waitForExistence(timeout: 5))
    }

    func testRowAndContextMenuChangeTheSameBookmarkWithoutOpeningTheQuote() {
        let app = self.launchApp()
        self.openLibrary(in: app)
        let bookmark = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library_bookmark_")).firstMatch
        XCTAssertTrue(bookmark.waitForExistence(timeout: 5))
        let id = bookmark.identifier
        let row = app.descendants(matching: .any)[id.replacingOccurrences(of: "library_bookmark_", with: "open_quote_")]
        self.tapElement(bookmark)
        XCTAssertTrue(bookmark.wait(for: \.label, toEqual: "Remove from Saved", timeout: 5))
        let saved = app.segmentedControls["saved_tab"].buttons["Saved"]
        self.tapElement(saved)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        let copy = app.buttons["Copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        self.tapElement(copy)
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.exists)

        row.press(forDuration: 1)
        let remove = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Remove from Saved", id)).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        self.tapElement(remove)
        XCTAssertTrue(app.buttons["Browse library"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
        XCTAssertTrue(saved.isSelected)
    }

    func testMissingAuthorBlocksSaveAndCreateAnotherClearsTheDraft() {
        let app = self.launchApp()
        self.openLibrary(in: app)
        self.tapElement(app.buttons["quote_create_menu"])
        let save = app.navigationBars["New Quote"].buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let quote = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Enter your quote text...")).firstMatch
        self.tapElement(quote)
        quote.typeText("The river flows.")
        self.tapElement(save)
        XCTAssertTrue(app.staticTexts["Author name is required"].waitForExistence(timeout: 5))
        let author = app.textFields["Required"]
        author.typeText("River reader")
        self.tapElement(save)
        let another = app.buttons["Create another"]
        XCTAssertTrue(another.waitForExistence(timeout: 5))
        self.tapElement(another)
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertEqual(author.value as? String, author.placeholderValue)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "0 of ")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(another.exists)
    }
}
