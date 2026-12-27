//
//  StudioResultUITests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import XCTest

extension RunicQuotesUITests {
    func testUnavailableTranslationOffersTransliterationWithoutSavingAnUnsupportedReading() {
        let app = self.requireApp()
        self.openStudio(in: app)
        self.tapElement(app.buttons["translation_mode_TRANSLATE"])
        let input = app.textViews["translation_input_editor"]
        self.tapElement(input)
        input.typeText("Quantum tacos")
        self.tapElement(app.buttons["translation_keyboard_done"])
        let fallback = self.findElement(in: app, identifier: "translation_try_transliteration", maxSwipes: 4)
        XCTAssertTrue(fallback.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No supported translation"].exists)
        XCTAssertFalse(app.buttons["translation_save_button"].exists)
        XCTAssertFalse(app.buttons["translation_copy_button"].exists)
        self.tapElement(fallback)
        let output = app.staticTexts["translation_output_text"]
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertFalse(output.label.isEmpty)
        XCTAssertEqual(input.value as? String, "Quantum tacos")
        XCTAssertTrue(app.buttons["translation_save_button"].isEnabled)
        XCTAssertFalse(fallback.exists)
        self.tapElement(app.buttons["translation_clear_button"])
        XCTAssertTrue(output.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["translation_save_button"].exists)
    }

    func testReadingDetailsAndWordBreakdownBelongToTheCurrentResult() {
        let app = self.requireApp()
        self.enterRealYoungerTranslation(in: app)
        let details = self.findElement(in: app, identifier: "translation_reading_details", maxSwipes: 5)
        self.tapElement(details)
        let support = app.descendants(matching: .any)["translation_support_badge"]
        XCTAssertTrue(support.waitForExistence(timeout: 5))
        XCTAssertEqual(support.label, "Support, Supported")
        self.tapElement(details)
        let words = self.findElement(in: app, identifier: "translation_word_by_word_button", maxSwipes: 5)
        self.tapElement(words)
        let wolf = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "wolf")).firstMatch
        XCTAssertTrue(wolf.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["úlfr"].exists)
        self.tapElement(words)
        XCTAssertTrue(wolf.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["translation_output_text"].exists)
    }
}
