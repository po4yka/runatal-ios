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

    func testFailedOpenBlocksWritesUntilRetryOpensTheLibrary() {
        let app = self.launchApp(extraEnvironment: [
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
            "UI_TEST_FAIL_FIRST_OPEN": "1",
        ])
        let retry = app.buttons["database_retry_button"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["quote_create_menu"].exists)
        XCTAssertFalse(app.otherElements["quote_card"].exists)
        self.tapElement(retry)
        self.waitForQuoteCard(in: app, timeout: 8)
        XCTAssertFalse(retry.exists)
    }

    func testOnboardingCanSelectScriptAndSkipReminder() {
        let app = self.makeApplication(extraEnvironment: [
            "SKIP_ONBOARDING": "0",
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
        ])
        app.launchArguments += ["-hasCompletedOnboarding", "NO"]
        app.launch()
        defer { app.terminate() }

        let intro = app.buttons["onboarding_intro_continue"]
        XCTAssertTrue(intro.waitForExistence(timeout: 12))
        self.tapElement(intro)
        let cirth = app.buttons["Cirth script"]
        XCTAssertTrue(cirth.waitForExistence(timeout: 5))
        self.tapElement(cirth)
        XCTAssertEqual(cirth.value as? String, "Selected")
        self.tapElement(app.buttons["onboarding_script_continue"])
        let skip = app.buttons["onboarding_skip_reminder"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        self.tapElement(skip)
        let finish = app.buttons["onboarding_finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        self.tapElement(finish)
        self.waitForQuoteCard(in: app, timeout: 8)
        let selected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Selected"), object: app.buttons["script_option_CIRTH"],
        )
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func testLegacyStoreMigratesAndShowsLegacyQuote() {
        let app = self.launchApp(extraEnvironment: [
            "UI_TEST_RESET_PERSISTENT_STORE": "1",
            "UI_TEST_INSTALL_LEGACY_STORE": "1",
        ])

        self.waitForQuoteCard(in: app, timeout: 8)
        self.assertNoFallbackBanner(in: app)

        let savedTab = self.tabButton(in: app, identifier: "saved_tab", labels: ["Saved"])
        XCTAssertTrue(savedTab.waitForExistence(timeout: 5))
        self.tapElement(savedTab)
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
