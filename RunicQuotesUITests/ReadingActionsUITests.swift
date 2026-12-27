//
//  ReadingActionsUITests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import XCTest

@MainActor
final class ReadingActionsUITests: RunicQuotesUITestCase {
    override var defaultLaunchEnvironment: [String: String] {
        var environment = super.defaultLaunchEnvironment
        environment["UI_TEST_RESET_PERSISTENT_STORE"] = "1"
        return environment
    }

    func testMovingAPassageChangesTheSelectedCollectionWithoutChangingTheText() throws {
        let app = requireApp()
        waitForQuoteCard(in: app)
        let original = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        func openDestinations() {
            tapElement(app.buttons["quote_actions_button"])
            let move = app.buttons["Move to collection"]
            XCTAssertTrue(move.waitForExistence(timeout: 5))
            tapElement(move)
            XCTAssertTrue(app.buttons["Stoic"].waitForExistence(timeout: 5))
        }
        openDestinations()
        let options = ["Stoic", "Tolkien", "Motivation"].map { app.buttons[$0] }
        let current = try XCTUnwrap(options.first { !$0.isEnabled })
        let destination = try XCTUnwrap(options.first { $0.isEnabled })
        tapElement(destination)
        XCTAssertTrue(destination.waitForNonExistence(timeout: 5))
        openDestinations()
        XCTAssertFalse(destination.isEnabled)
        XCTAssertTrue(current.isEnabled)
        tapElement(current)
        XCTAssertTrue(current.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, original)
    }

    func testReadingModeCanReturnToTheSameDailyPassage() {
        let app = requireApp()
        waitForQuoteCard(in: app)
        let daily = app.staticTexts["quoteText"].value as? String
        XCTAssertNotNil(daily)
        let menu = app.buttons["quote_collection_menu"]
        for mode in ["Random", "Daily"] {
            tapElement(menu)
            let option = app.buttons[mode]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            tapElement(option)
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH %@", mode), object: menu)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        }
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, daily)
    }

    func testStudioKeepsTheChosenFidelityWhenSettingsClose() {
        let app = requireApp()
        openStudio(in: app)
        selectYoungerTranslationScript(in: app)
        tapElement(app.buttons["translation_mode_TRANSLATE"])
        let fidelity = app.buttons["translation_fidelity_menu"]
        XCTAssertTrue(fidelity.waitForExistence(timeout: 5))
        tapElement(fidelity)
        let readable = app.buttons["Readable"]
        XCTAssertTrue(readable.waitForExistence(timeout: 5))
        tapElement(readable)
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "Readable"), object: fidelity)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        openSettings(in: app)
        let paper = findElement(in: app, identifier: "settings_theme_Parchment", maxSwipes: 4)
        tapElement(paper)
        XCTAssertEqual(paper.value as? String, "Selected")
        closeSettings(in: app)
        XCTAssertTrue(fidelity.waitForExistence(timeout: 5))
        XCTAssertTrue((fidelity.value as? String)?.contains("Readable") == true)
    }

    func testDecorativeRunePreferencePersistsAndTipsCanBeReplayed() {
        let app = requireApp()
        openSettings(in: app)
        let toggle = app.switches["settings_widget_glyph"]
        self.reveal(toggle, in: app)
        let original = toggle.value as? String
        XCTAssertNotNil(original)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", original == "1" ? "0" : "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        let replay = app.buttons["settings_show_tips_again_button"]
        self.reveal(replay, in: app)
        tapElement(replay)
        let tips = app.alerts["Reading tips"]
        XCTAssertTrue(tips.waitForExistence(timeout: 5))
        XCTAssertTrue(tips.staticTexts["Tips will appear again as you read."].exists)
        tapElement(tips.buttons["OK"])
        closeSettings(in: app)
        openSettings(in: app)
        self.reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, original == "1" ? "0" : "1")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0 ..< 10 {
            if element.exists, element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    #if targetEnvironment(simulator)
        func testPhotoExportCreatesAnImageOnlyAfterPermissionIsGranted() {
            let app = requireApp()
            waitForQuoteCard(in: app)
            tapElement(app.buttons["quote_share_button"])
            XCTAssertTrue(app.images["share_preview"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts["Saved to Photos"].exists)
            tapElement(app.buttons["share_save"])
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "Allow Adding Photos Only", "Allow Adding Only", "Add Only"])).firstMatch
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(app.staticTexts["Saved to Photos"].waitForExistence(timeout: 12))
            XCTAssertFalse(app.alerts["Could not save the image"].exists)
            XCTAssertTrue(app.buttons["share_save"].isEnabled)
        }

        func testCopyChoicesAndSystemShareSheetAreAvailableForTheSamePassage() {
            let app = requireApp()
            waitForQuoteCard(in: app)
            tapElement(app.buttons["quote_share_button"])
            let preview = app.images["share_preview"]
            XCTAssertTrue(preview.waitForExistence(timeout: 8))
            let original = preview.label
            for choice in ["Copy runes", "Copy with source"] {
                tapElement(app.buttons["share_copy"])
                let button = app.buttons[choice]
                XCTAssertTrue(button.waitForExistence(timeout: 5))
                tapElement(button)
                XCTAssertTrue(button.waitForNonExistence(timeout: 5))
                XCTAssertEqual(preview.label, original)
            }
            tapElement(app.buttons["share_action"])
            XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 8))
        }
    #endif
}
