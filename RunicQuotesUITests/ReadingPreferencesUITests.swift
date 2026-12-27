//
//  ReadingPreferencesUITests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import XCTest

@MainActor
final class ReadingPreferencesUITests: RunicQuotesUITestCase {
    override var defaultLaunchEnvironment: [String: String] {
        var environment = super.defaultLaunchEnvironment
        environment["UI_TEST_RESET_PERSISTENT_STORE"] = "1"
        return environment
    }

    func testResetRequiresConfirmationAndRestoresTheDefaultTheme() {
        let app = self.requireApp()
        self.openSettings(in: app)
        let alternative = self.findElement(in: app, identifier: "settings_theme_Parchment", maxSwipes: 4)
        self.tapElement(alternative)
        self.assertValue("Selected", on: alternative)
        let reset = app.buttons["settings_reset_defaults_button"]
        self.tapElement(reset)
        self.cancelConfirmation(in: app, action: "Reset")
        self.assertValue("Selected", on: alternative)
        self.tapElement(reset)
        let confirm = app.buttons["Reset"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        self.tapElement(confirm)
        self.assertValue("Selected", on: app.buttons["settings_theme_Obsidian"])
        XCTAssertFalse(reset.isEnabled)
    }

    func testWidgetConsentDefaultsToOffAndPersistsBothChoices() {
        var app = self.requireApp()
        for (before, after) in [("0", "1"), ("1", "0")] {
            let toggle = self.personalPassages(in: app)
            XCTAssertEqual(toggle.value as? String, before)
            // The accessibility frame includes the label. Tap the switch at its trailing edge.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            self.assertValue(after, on: toggle)
            self.closeSettings(in: app)
            app = self.launchApp(extraEnvironment: ["UI_TEST_RESET_PERSISTENT_STORE": "0"])
            self.waitForQuoteCard(in: app)
        }
        self.assertValue("0", on: self.personalPassages(in: app))
    }

    func testReadingPresetChangesTheReaderAndPersistsItsPairing() {
        let app = self.requireApp()
        let preset = self.cirthPreset(in: app)
        XCTAssertEqual(preset.value as? String, "Not selected")
        self.tapElement(preset)
        self.assertValue("Selected", on: preset)
        self.closeSettings(in: app)
        self.waitForQuoteCard(in: app)
        let reading = app.staticTexts["runic_text"]
        let cirth = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "Certh "), object: reading)
        XCTAssertEqual(XCTWaiter.wait(for: [cirth], timeout: 5), .completed)
        let relaunched = self.launchApp(extraEnvironment: ["UI_TEST_RESET_PERSISTENT_STORE": "0"])
        self.waitForQuoteCard(in: relaunched)
        self.assertValue("Selected", on: self.cirthPreset(in: relaunched))
    }

    func testRuneDetailWrapsWithinTheSelectedCatalogAndReturnsToTheFirstGlyph() {
        let app = self.requireApp()
        self.openRunes(in: app)
        self.selectScript(in: app, identifier: "rune_script_selector", script: "CIRTH")
        let first = app.descendants(matching: .any)["rune_cirth-erebor-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        self.tapElement(first)
        let glyph = app.staticTexts["rune_detail_glyph"]
        XCTAssertTrue(glyph.waitForExistence(timeout: 5))
        XCTAssertEqual(glyph.label, "Certh 1")
        for (button, name) in [("rune_previous", "Certh 58"), ("rune_next", "Certh 1"), ("rune_next", "Certh 2")] {
            self.tapElement(app.buttons[button])
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", name), object: glyph)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        }
    }

    func testKeepEditingPreservesDraftAndDiscardClearsIt() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let create = app.buttons["quote_create_menu"]
        self.tapElement(create)
        let editor = app.navigationBars["New Quote"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let author = app.textFields["Required"]
        self.tapElement(author)
        author.typeText("Unpublished author")
        let cancel = editor.buttons["Cancel"]
        self.tapElement(cancel)
        self.cancelConfirmation(in: app, action: "Discard changes")
        self.assertValue("Unpublished author", on: author)
        self.tapElement(cancel)
        let discard = app.buttons["Discard changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        self.tapElement(discard)
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        self.tapElement(create)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(author.value as? String, author.placeholderValue)
        self.tapElement(cancel)
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
    }

    private func cancelConfirmation(in app: XCUIApplication, action: String) {
        // iOS presents the confirmation as a popover with a separate dismiss region.
        let button = app.buttons[action]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let dismiss = app.otherElements["PopoverDismissRegion"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
        dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }

    private func personalPassages(in app: XCUIApplication) -> XCUIElement {
        self.openSettings(in: app)
        let toggle = app.switches["settings_widget_personal"]
        for _ in 0 ..< 5 {
            if toggle.exists, toggle.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(toggle.isHittable)
        return toggle
    }

    private func cirthPreset(in app: XCUIApplication) -> XCUIElement {
        self.openSettings(in: app)
        let disclosure = app.buttons["Reading presets"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        self.tapElement(disclosure)
        let preset = app.buttons["settings_preset_Cirth_Lore"]
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        return preset
    }

    private func assertValue(_ value: String, on element: XCUIElement) {
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
    }
}
