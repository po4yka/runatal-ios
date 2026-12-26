//
//  RunicQuotesUITests.swift
//  RunicQuotes
//
//  Created by Claude on 30.10.25.
//

import XCTest

@MainActor
final class RunicQuotesUITests: RunicQuotesUITestCase {

    override var defaultLaunchEnvironment: [String: String] {
        var environment = super.defaultLaunchEnvironment
        environment["UI_TEST_RESET_PERSISTENT_STORE"] = "1"
        return environment
    }

    // MARK: - Launch Tests

    func testAppLaunches() {
        // Then: App should launch successfully
        let app = self.requireApp()
        XCTAssertTrue(app.state == .runningForeground, "App should be running")
    }

    func testTabBarExists() {
        let app = self.requireApp()
        // The first frame can still be opening the store. Tabs mount with the ready library.
        self.waitForQuoteCard(in: app)
        self.assertNoFallbackBanner(in: app)
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.exists, "Tab bar should exist")

        for (id, label) in [("home_tab", "Read"), ("search_tab", "Library"), ("studio_tab", "Studio"), ("runes_tab", "Runes")] {
            XCTAssertTrue(self.tabButton(in: app, identifier: id, labels: [label]).exists)
        }
    }

    // MARK: - Quote View Tests

    func testQuoteViewDisplaysQuote() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
    }

    func testScriptSelectorExists() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let menu = app.descendants(matching: .any)["quote_script_selector"]
        XCTAssertEqual(menu.value as? String, "Elder Futhark")
        menu.tap()
        for script in ["ELDER_FUTHARK", "YOUNGER_FUTHARK", "CIRTH"] {
            XCTAssertTrue(app.buttons["script_option_\(script)"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons.matching(identifier: "script_option_\(script)").count, 1)
        }
        app.buttons["script_option_ELDER_FUTHARK"].tap()
    }

    func testSwitchingScripts() {
        let app = self.requireApp()
        for script in ["YOUNGER_FUTHARK", "CIRTH", "ELDER_FUTHARK"] {
            self.selectHomeScript(in: app, script: script)
            let inscription = app.staticTexts["runic_text"]
            XCTAssertTrue(inscription.exists)
            XCTAssertGreaterThan(inscription.frame.width, 0)
            XCTAssertGreaterThanOrEqual(inscription.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(inscription.frame.maxX, app.frame.maxX)
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "Home-\(script)-actual-registered-font"
            attachment.lifetime = .keepAlways
            self.add(attachment)
        }
    }

    func testNextQuoteButton() {
        // Given: App loaded with quote
        let app = self.requireApp()
        let nextButton = app.buttons["quote_next_button"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5), "Next button should exist")

        // When: Tapping next button
        nextButton.tap()

        // Then: Should still be interactive
        XCTAssertTrue(nextButton.exists, "Next button should still exist")
    }

    func testSingleNextActionKeepsReadingContextAndRevealsTheNewPassage() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let next = app.buttons["quote_next_button"]
        let context = app.descendants(matching: .any)["quote_collection_menu"]
        XCTAssertEqual(app.buttons.matching(identifier: "quote_next_button").count, 1)
        XCTAssertTrue(next.isHittable)
        XCTAssertTrue(app.frame.contains(next.frame))
        XCTAssertEqual(context.value as? String, "All, Daily")
        let original = app.staticTexts["quoteText"].value as? String
        XCTAssertNotNil(original)
        next.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "All, Random"), object: context)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        XCTAssertNotEqual(app.staticTexts["quoteText"].value as? String, original)
        self.openSettings(in: app)
        self.closeSettings(in: app)
        XCTAssertTrue(next.isHittable)
        XCTAssertEqual(context.value as? String, "All, Random")
    }

    func testShortPassageAndInspectorAreReadableWithoutLosingTheOriginal() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        self.tapElement(search)
        search.typeText("Harja")
        let link = self.button(containingLabel: "Harja", in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        self.tapElement(link)
        self.waitForQuoteCard(in: app)
        for field in [app.staticTexts["runic_text"], app.staticTexts["quoteText"], app.staticTexts["authorText"], app.buttons["quote_next_button"]] {
            XCTAssertTrue(app.frame.contains(field.frame))
            XCTAssertGreaterThan(field.frame.height, 0)
        }
        let quote = app.staticTexts["quoteText"]
        XCTAssertEqual(quote.value as? String, "Harja")
        self.tapElement(app.buttons["quote_inspect_button"])
        let rune = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspect_'")).firstMatch
        XCTAssertTrue(rune.waitForExistence(timeout: 5))
        self.tapElement(rune)
        XCTAssertTrue(app.staticTexts["rune_detail_glyph"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        self.tapElement(app.buttons["inspector_done"])
        XCTAssertTrue(quote.waitForExistence(timeout: 5))
        XCTAssertEqual(quote.value as? String, "Harja")
    }

    func testSaveButton() {
        // Given: App loaded
        let app = self.requireApp()
        let saveButton = app.buttons["quote_save_button"]

        XCTAssertTrue(saveButton.waitForExistence(timeout: 5))
        saveButton.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "Saved"), object: saveButton)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
    }

    // MARK: - Settings View Tests

    func testNavigateToSettings() {
        let app = self.requireApp()
        self.openSettings(in: app)

        let header = self.findElement(in: app, identifier: "settings_header", maxSwipes: 2)
        XCTAssertTrue(header.waitForExistence(timeout: 5), "Settings header should appear")
    }

    func testSettingsViewHasScriptSelection() {
        let app = self.requireApp()
        self.openSettings(in: app)

        let scriptSection = self.findElement(in: app, identifier: "settings_script_section", maxSwipes: 3)
        XCTAssertTrue(scriptSection.waitForExistence(timeout: 5), "Script section should exist")
    }

    func testSettingsViewHasFontSelection() {
        let app = self.requireApp()
        self.openSettings(in: app)

        let fontSection = self.findElement(in: app, identifier: "settings_font_section", maxSwipes: 4)
        XCTAssertTrue(fontSection.waitForExistence(timeout: 5), "Font section should exist")
    }

    func testSettingsViewHasWidgetMode() {
        let app = self.requireApp()
        self.openSettings(in: app)

        let widgetSection = self.findElement(in: app, identifier: "settings_widget_section", maxSwipes: 5)
        XCTAssertTrue(widgetSection.waitForExistence(timeout: 5), "Widget section should exist")
    }

    func testSettingsViewHasAboutSection() {
        let app = self.requireApp()
        self.openSettings(in: app)

        let aboutSection = self.findElement(in: app, identifier: "settings_about_section", maxSwipes: 6)
        XCTAssertTrue(aboutSection.waitForExistence(timeout: 5), "About section should exist")
        XCTAssertFalse(aboutSection.staticTexts["Rate on App Store"].exists)
        XCTAssertTrue(aboutSection.buttons["settings_show_tips_again_button"].exists)
    }

    // MARK: - Studio and Creation

    func testStudioTabOpensWithTransliterationSelected() {
        let app = self.requireApp()
        self.openStudio(in: app)
        self.assertTranslationScreenVisible(in: app)
        let mode = app.buttons["translation_mode_TRANSLITERATE"]
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        XCTAssertEqual(mode.value as? String, "Selected")
        XCTAssertTrue(app.textViews["translation_input_editor"].exists)
        XCTAssertFalse(app.buttons["translation_save_button"].exists)
    }

    func testLibraryAddButtonOpensTheNewQuoteEditor() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let create = app.buttons["quote_create_menu"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        self.tapElement(create)
        let editor = app.navigationBars["New Quote"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(editor.buttons["Cancel"].exists)
        XCTAssertTrue(editor.buttons["Save"].exists)
    }

    func testStudioKeepsTheCurrentTranslationAcrossTabsAndSettings() {
        let app = self.requireApp()
        self.enterRealYoungerTranslation(in: app)
        let output = self.findElement(in: app, identifier: "translation_output_text", maxSwipes: 4)
        XCTAssertEqual(output.label, "ᚢᛚᚠᚱ ᚢᛅᛁᚦᛁᚱ ᚢᛘ ᚾᚢᛏᛏ")
        self.openLibrary(in: app)
        XCTAssertTrue(app.buttons["quote_create_menu"].waitForExistence(timeout: 5))
        self.openStudio(in: app)
        self.assertTranslationScreenVisible(in: app)
        self.openSettings(in: app)
        let done = app.buttons["settings_done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        self.tapElement(done)
        self.assertTranslationScreenVisible(in: app)
        XCTAssertEqual(app.textViews["translation_input_editor"].value as? String, "The wolf hunts at night")
        XCTAssertEqual(app.buttons["translation_mode_TRANSLATE"].value as? String, "Selected")
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertEqual(output.label, "ᚢᛚᚠᚱ ᚢᛅᛁᚦᛁᚱ ᚢᛘ ᚾᚢᛏᛏ")
    }

    func testTranslationScreenSupportsModeSwitchAndAccuracyContext() {
        let app = self.requireApp()
        self.openStudio(in: app)
        self.assertTranslationScreenVisible(in: app)

        let input = app.textViews["translation_input_editor"]
        XCTAssertTrue(input.waitForExistence(timeout: 5), "Translation input should exist")

        input.tap()
        input.typeText("Honor the old ways")

        let translateButton = app.buttons["translation_mode_TRANSLATE"]
        XCTAssertTrue(translateButton.waitForExistence(timeout: 5), "Translate mode should exist")
        self.tapElement(translateButton)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: translateButton)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)

        let accuracyButton = app.buttons["translation_accuracy_button"]
        XCTAssertTrue(accuracyButton.waitForExistence(timeout: 5), "Accuracy button should exist")
        accuracyButton.tap()

        let accuracyTitle = app.navigationBars["Accuracy & Context"]
        XCTAssertTrue(accuracyTitle.waitForExistence(timeout: 5), "Accuracy screen should appear")
        let initial = XCTAttachment(screenshot: app.screenshot())
        initial.name = "Accuracy-context-before-guidance-scroll"
        initial.lifetime = .keepAlways
        self.add(initial)

        let guidance = self.findStaticText(in: app, text: "How to read the results", maxSwipes: 4)
        XCTAssertTrue(guidance.exists, "Accuracy guidance should exist")
        self.tapElement(guidance)
        XCTAssertTrue(guidance.isHittable, "Accuracy guidance should be visible")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Visible-accuracy-guidance"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testTranslationScreenShowsEnglishOnlyBannerAndEvidenceBadges() {
        let app = self.requireApp()
        self.enterRealYoungerTranslation(in: app)
        let banner = self.findElement(in: app, identifier: "translation_source_language_banner", maxSwipes: 4)
        XCTAssertTrue(banner.exists)
        XCTAssertTrue(banner.label.contains("English"))
        let badge = self.findElement(in: app, identifier: "translation_evidence_badge", maxSwipes: 4)
        XCTAssertTrue(badge.exists)
        XCTAssertEqual(badge.label, "Reconstructed")
        let output = self.findElement(in: app, identifier: "translation_output_text", maxSwipes: 5)
        XCTAssertTrue(output.exists)
        XCTAssertEqual(output.label, "ᚢᛚᚠᚱ ᚢᛅᛁᚦᛁᚱ ᚢᛘ ᚾᚢᛏᛏ")
        self.tapElement(output)
        XCTAssertTrue(output.isHittable)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Real-Younger-translation-with-evidence"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testTranslationScreenCanOpenSourcesSheet() {
        let app = self.requireApp()
        self.enterRealYoungerTranslation(in: app)
        let source = self.findElement(in: app, identifier: "translation_primary_source_label", maxSwipes: 4)
        XCTAssertTrue(source.exists)
        XCTAssertFalse(source.label.isEmpty)
        let sourceLabel = source.label
        let sources = self.findElement(in: app, identifier: "translation_sources_button", maxSwipes: 4)
        XCTAssertTrue(sources.exists)
        self.tapElement(sources)
        XCTAssertTrue(app.navigationBars["Sources"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[sourceLabel].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-translation-provenance-sheet"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    private func enterRealYoungerTranslation(in app: XCUIApplication) {
        self.openStudio(in: app)
        self.selectYoungerTranslationScript(in: app)
        let mode = app.buttons["translation_mode_TRANSLATE"]
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        self.tapElement(mode)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: mode)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        let input = self.findElement(in: app, identifier: "translation_input_editor", maxSwipes: 3)
        XCTAssertTrue(input.exists)
        self.tapElement(input)
        input.typeText("The wolf hunts at night")
        let done = app.buttons["translation_keyboard_done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        self.tapElement(done)
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
    }

}

extension RunicQuotesUITests {
    func testSavedReadingShowsAssessmentAndSourceOnFirstPresentation() {
        let app = self.requireApp()
        self.enterRealYoungerTranslation(in: app)
        let source = app.staticTexts["translation_primary_source_label"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        let sourceLabel = source.label
        XCTAssertFalse(sourceLabel.isEmpty)
        self.tapElement(app.buttons["translation_save_button"])
        let open = app.buttons["Open passage"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        self.tapElement(open)
        let assessment = app.buttons["saved_assessment_sources_button"]
        XCTAssertTrue(assessment.waitForExistence(timeout: 5))
        self.tapElement(assessment)
        XCTAssertTrue(app.navigationBars["Saved result sources"].waitForExistence(timeout: 5))
        let disclosure = app.staticTexts["saved_assessment_disclosure"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        XCTAssertTrue(disclosure.label.contains("Saved engine"))
        XCTAssertTrue(app.staticTexts[sourceLabel].waitForExistence(timeout: 5))
    }

    func testReplacingSavedReadingDismissesKeyboardBeforeOfferingCopy() {
        let app = self.requireApp()
        self.openStudio(in: app)
        self.tapElement(app.buttons["Wolf"])
        self.tapElement(app.buttons["translation_save_button"])
        self.tapElement(app.buttons["Open passage"])
        self.waitForQuoteCard(in: app)
        self.tapElement(app.buttons["quote_actions_button"])
        self.tapElement(app.buttons["Edit quote"])
        let quote = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Quote, required")).firstMatch
        XCTAssertTrue(quote.waitForExistence(timeout: 5))
        self.tapElement(quote)
        quote.typeText("s")
        self.tapElement(app.navigationBars["Edit Quote"].buttons["Done"])
        let copy = app.buttons["Save a copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(copy.isHittable)
        XCTAssertTrue(app.buttons["Replace reading"].isHittable)
    }

    func testWidgetPreviewLabelsEachHomeAndLockScreenSize() {
        let app = self.requireApp()
        self.openSettings(in: app)
        let preview = self.findElement(in: app, identifier: "settings_widget_preview", maxSwipes: 12)
        XCTAssertTrue(preview.exists)
        self.tapElement(preview)
        XCTAssertTrue(app.navigationBars["Widget preview"].waitForExistence(timeout: 5))
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "Home-Screen-widget-previews"
        home.lifetime = .keepAlways
        self.add(home)
        for name in ["Home Screen", "Small", "Medium", "Large", "Lock Screen", "Circular", "Rectangular", "Inline"] {
            let heading = self.findStaticText(in: app, text: name, maxSwipes: 4)
            XCTAssertTrue(heading.exists, "Missing widget preview section \(name)")
        }
        let inline = app.staticTexts["Inline"]
        for _ in 0 ..< 6 where !app.frame.contains(inline.frame) {
            app.swipeUp()
        }
        XCTAssertTrue(app.frame.contains(inline.frame))
        let lock = XCTAttachment(screenshot: app.screenshot())
        lock.name = "Lock-Screen-widget-previews"
        lock.lifetime = .keepAlways
        self.add(lock)
    }

    func testEmptyEditorIdentifiesBothRequiredFields() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        self.tapElement(app.buttons["quote_create_menu"])
        let editor = app.navigationBars["New Quote"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        self.tapElement(editor.buttons["Save"])
        XCTAssertTrue(app.staticTexts["Quote text is required"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Author name is required"].exists)
        XCTAssertEqual(app.textFields["Required"].label, "Author, required")
        let dismissKeyboard = app.buttons["editor_dismiss_keyboard"]
        XCTAssertTrue(dismissKeyboard.waitForExistence(timeout: 5))
        self.tapElement(dismissKeyboard)
        XCTAssertTrue(dismissKeyboard.waitForNonExistence(timeout: 5))
        XCTAssertTrue(editor.exists)
    }

    // MARK: - Navigation Tests

    func testCollectionShelfSelectsTheMatchingHomeStream() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let collections = app.buttons["library_collections_button"]
        self.tapElement(collections)
        let shelf = self.findElement(in: app, identifier: "collection_Tolkien", maxSwipes: 4)
        XCTAssertTrue(shelf.exists)
        self.tapElement(shelf)
        self.tapElement(app.buttons["read_collection_button"])
        self.waitForQuoteCard(in: app)
        let selection = app.descendants(matching: .any)["quote_collection_menu"]
        XCTAssertTrue(selection.exists)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", "Tolkien,"), object: selection)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func testSwitchBetweenTabs() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let original = app.staticTexts["quoteText"].value as? String
        self.openLibrary(in: app)
        self.openStudio(in: app)
        self.openRunes(in: app)
        self.tapElement(self.tabButton(in: app, identifier: "home_tab", labels: ["Read"]))
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, original)
    }

    func testAccessibilityLabels() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(self.tabButton(in: app, identifier: "home_tab", labels: ["Read"]).label, "Read")
        XCTAssertEqual(app.buttons["settings_tab"].label, "Settings")
        XCTAssertEqual(app.buttons["quote_inspect_button"].label, "Inspect runes")
        XCTAssertEqual(app.buttons["quote_share_button"].label, "Share quote")
    }

    // MARK: - Performance Tests

    func testLaunchPerformance() {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = self.makeApplication()
            app.launch()
        }
    }

    func testTabSwitchingPerformance() {
        let app = self.requireApp()
        let libraryTab = self.tabButton(in: app, identifier: "search_tab", labels: ["Library"])
        let homeTab = self.tabButton(in: app, identifier: "home_tab", labels: ["Read"])

        measure {
            self.tapElement(libraryTab)
            self.tapElement(homeTab)
        }
    }
}
