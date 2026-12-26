//
//  RunicQuotesUISmokeTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import XCTest

@MainActor
final class RunicQuotesUISmokeTests: RunicQuotesUITestCase {
    private let legacyQuoteText = "Legacy store quote survives migration."

    override var launchesAppInSetUp: Bool {
        false
    }

    func testCleanLaunchShowsMainQuoteWithoutFallbackBanner() {
        let app = self.launchApp(extraEnvironment: [
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
        ])

        self.waitForQuoteCard(in: app, timeout: 8)
        self.assertNoFallbackBanner(in: app)
    }

    func testBackgroundCoverReleasesThePresentedSheetWhenReturningToTheApp() {
        let app = self.launchApp(extraEnvironment: ["UI_TEST_RESET_PERSISTENT_STORE": "1"])
        self.waitForQuoteCard(in: app, timeout: 8)
        self.openSettings(in: app)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        let done = app.buttons["settings_done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.isHittable)
        self.closeSettings(in: app)
        self.waitForQuoteCard(in: app)
    }

    func testFailedOpenBlocksWritesUntilRetryOpensTheLibrary() {
        let app = self.launchApp(extraEnvironment: [
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
            "UI_TEST_FAIL_FIRST_OPEN": "1",
        ])
        let retry = app.buttons["database_retry_button"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8))
        XCTAssertFalse(app.tabBars.buttons["Library"].exists)
        XCTAssertFalse(app.buttons["quote_save_button"].exists)
        XCTAssertFalse(app.otherElements["quote_card"].exists)
        self.tapElement(retry)
        self.waitForQuoteCard(in: app, timeout: 8)
        XCTAssertFalse(retry.exists)
    }

    func testOnboardingCanSelectScriptAndSkipReminder() {
        let app = self.launchApp(extraEnvironment: [
            "SKIP_ONBOARDING": "0",
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
        ])

        self.waitForQuoteCard(in: app, timeout: 12)
        XCTAssertFalse(app.buttons["onboarding_intro_continue"].exists)
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].exists)
        let selector = app.descendants(matching: .any)["quote_script_selector"]
        XCTAssertTrue(selector.waitForExistence(timeout: 5))
        XCTAssertEqual(selector.value as? String, "Elder Futhark")

        self.openSettings(in: app)
        let cirth = self.findElement(in: app, identifier: "settings_script_Cirth (Angerthas)", maxSwipes: 4)
        XCTAssertTrue(cirth.waitForExistence(timeout: 5))
        self.tapElement(cirth)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: cirth)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        let reminder = self.findElement(in: app, identifier: "daily_reminder_enabled", maxSwipes: 7)
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertEqual(reminder.value as? String, "0", "Choosing a script must leave reminders off")
        self.closeSettings(in: app)

        self.waitForQuoteCard(in: app)
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Cirth (Angerthas)"), object: selector)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].exists)
    }

    func testLegacyStoreMigratesAndShowsLegacyQuote() {
        let app = self.launchApp(extraEnvironment: [
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
            "UI_TEST_INSTALL_LEGACY_STORE": "1",
        ])

        self.waitForQuoteCard(in: app, timeout: 8)
        self.assertNoFallbackBanner(in: app)

        self.openLibrary(in: app)
        let saved = app.segmentedControls["saved_tab"].buttons["Saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        self.tapElement(saved)
        XCTAssertTrue(saved.isSelected, "The legacy bookmark must be present in the Saved filter")
        let legacyIdentity = app.buttons["open_quote_7B5D7832-E0A4-4E76-91F1-D06F3559E3A5"]
        XCTAssertTrue(legacyIdentity.waitForExistence(timeout: 8), "The original bookmarked UUID must survive migration")
        self.tapElement(legacyIdentity)
        self.waitForQuoteCard(in: app)
        let quote = app.staticTexts["quoteText"]
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", self.legacyQuoteText), object: quote)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 8), .completed)
        self.selectHomeScript(in: app, script: "ELDER_FUTHARK")
        let runic = app.descendants(matching: .any)["runic_text"]
        XCTAssertEqual(runic.value as? String, "ᛚᛖᚷᚨᚲᛁ", "Exact user-owned legacy rune text must survive")
        self.assertNoFallbackBanner(in: app)
    }
}
