//
//  RunicQuotesUITestCase.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import XCTest

@MainActor
class RunicQuotesUITestCase: XCTestCase {
    private(set) var app: XCUIApplication?

    var launchesAppInSetUp: Bool {
        true
    }

    var defaultLaunchEnvironment: [String: String] {
        [
            "UI_TESTING": "1",
            "SKIP_ONBOARDING": "1",
        ]
    }

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false

        if self.launchesAppInSetUp {
            _ = self.launchApp()
        }
    }

    @MainActor
    override func tearDown() async throws {
        if let app, app.state != .notRunning {
            app.terminate()
        }
        self.app = nil
    }

    @discardableResult
    func launchApp(extraEnvironment: [String: String] = [:]) -> XCUIApplication {
        if let app, app.state != .notRunning {
            app.terminate()
        }

        let app = XCUIApplication()
        var environment = self.defaultLaunchEnvironment
        for (key, value) in extraEnvironment {
            environment[key] = value
        }
        app.launchEnvironment = environment
        app.launch()
        self.app = app
        return app
    }

    func makeApplication(extraEnvironment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        var environment = self.defaultLaunchEnvironment
        for (key, value) in extraEnvironment {
            environment[key] = value
        }
        app.launchEnvironment = environment
        return app
    }

    func requireApp(
        file: StaticString = #filePath,
        line: UInt = #line,
    ) -> XCUIApplication {
        guard let app else {
            XCTFail("XCUIApplication was not initialized", file: file, line: line)
            return XCUIApplication()
        }

        return app
    }

    func waitForQuoteCard(in app: XCUIApplication, timeout: TimeInterval = 5) {
        XCTAssertTrue(app.otherElements["quote_card"].waitForExistence(timeout: timeout), "Quote card should appear")
        XCTAssertTrue(app.staticTexts["quoteText"].waitForExistence(timeout: timeout), "Quote text should appear")
        XCTAssertTrue(app.staticTexts["authorText"].waitForExistence(timeout: timeout), "Author should appear")
    }

    func assertNoFallbackBanner(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        XCTAssertFalse(
            app.otherElements["database_error_banner"].exists,
            "App should be using the persistent store instead of the in-memory fallback",
            file: file,
            line: line,
        )
    }

    func openLibrary(in app: XCUIApplication) {
        self.tapElement(self.tabButton(in: app, identifier: "search_tab", labels: ["Library"]))
    }

    func openRunes(in app: XCUIApplication) {
        self.tapElement(self.tabButton(in: app, identifier: "runes_tab", labels: ["Runes"]))
    }

    func openStudio(in app: XCUIApplication) {
        self.tapElement(self.tabButton(in: app, identifier: "studio_tab", labels: ["Studio"]))
        self.assertTranslationScreenVisible(in: app)
    }

    func assertTranslationScreenVisible(in app: XCUIApplication) {
        let accuracyButton = self.findElement(in: app, identifier: "translation_accuracy_button", maxSwipes: 1)
        XCTAssertTrue(accuracyButton.waitForExistence(timeout: 5), "Accuracy button should exist")
    }

    func selectYoungerTranslationScript(in app: XCUIApplication) {
        self.selectScript(in: app, identifier: "translation_script_selector", script: "YOUNGER_FUTHARK")
    }

    func selectHomeScript(in app: XCUIApplication, script: String) {
        self.waitForQuoteCard(in: app)
        self.selectScript(in: app, identifier: "quote_script_selector", script: script)
        self.waitForQuoteCard(in: app)
    }

    func selectScript(in app: XCUIApplication, identifier: String, script: String) {
        let menu = app.descendants(matching: .any)[identifier]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        self.tapElement(menu)
        let label = ["ELDER_FUTHARK": "Elder Futhark", "YOUNGER_FUTHARK": "Younger Futhark", "CIRTH": "Cirth (Angerthas)"][script] ?? script
        let option = self.button(in: app, identifier: "script_option_\(script)", labels: [label])
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        self.tapElement(option)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", label), object: menu)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func openSettings(in app: XCUIApplication) {
        let button = app.buttons["settings_tab"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        self.tapElement(button)
        XCTAssertTrue(app.buttons["settings_done"].waitForExistence(timeout: 5))
    }

    func closeSettings(in app: XCUIApplication) {
        let button = app.buttons["settings_done"]
        self.tapElement(button)
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }

    func tabButton(in app: XCUIApplication, identifier: String, labels: [String]) -> XCUIElement {
        let identifiedButton = app.tabBars.buttons[identifier]
        if identifiedButton.waitForExistence(timeout: 1) {
            return identifiedButton
        }

        for label in labels {
            let labeledButton = app.tabBars.buttons[label]
            if labeledButton.waitForExistence(timeout: 1) {
                return labeledButton
            }
        }

        return identifiedButton
    }

    func button(in app: XCUIApplication, identifier: String, labels: [String]) -> XCUIElement {
        let identifiedButton = app.buttons[identifier]
        if identifiedButton.waitForExistence(timeout: 1) {
            return identifiedButton
        }

        for label in labels {
            let labeledButton = app.buttons[label]
            if labeledButton.waitForExistence(timeout: 1) {
                return labeledButton
            }
        }

        return identifiedButton
    }

    func button(containingLabel label: String, in app: XCUIApplication) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS[c] %@", label)
        return app.buttons.matching(predicate).firstMatch
    }

    func scriptSelectorOption(
        in app: XCUIApplication,
        identifier: String,
        index: Int,
    ) -> XCUIElement {
        app.buttons.matching(identifier: identifier).element(boundBy: index)
    }

    func findElement(
        in app: XCUIApplication,
        identifier: String,
        maxSwipes: Int,
    ) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch

        for _ in 0 ... maxSwipes {
            if element.exists {
                return element
            }
            app.swipeUp()
        }

        for _ in 0 ... maxSwipes {
            if element.exists {
                return element
            }
            app.swipeDown()
        }

        return element
    }

    func findStaticText(
        in app: XCUIApplication,
        text: String,
        maxSwipes: Int,
    ) -> XCUIElement {
        let label = app.staticTexts[text]

        for _ in 0 ... maxSwipes {
            if label.exists {
                return label
            }
            app.swipeUp()
        }

        for _ in 0 ... maxSwipes {
            if label.exists {
                return label
            }
            app.swipeDown()
        }

        return label
    }

    func tapElement(_ element: XCUIElement) {
        // Native tap resolves a hit point and scrolls an offscreen element into view.
        // A coordinate fallback can hit the keyboard or a different visible control.
        element.tap()
    }

}
