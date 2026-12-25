//
//  LibraryInteractionUITests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import XCTest

@MainActor
final class LibraryInteractionUITests: RunicQuotesUITestCase {
    override var defaultLaunchEnvironment: [String: String] {
        var environment = super.defaultLaunchEnvironment
        environment["UI_TEST_RESET_PERSISTENT_STORE"] = "1"
        return environment
    }

    func testSettingsShowsTheScriptSelectedOnHomeAfterReturning() {
        let app = self.requireApp()
        self.openSettings(in: app)
        let elder = self.findElement(in: app, identifier: "settings_script_Elder Futhark", maxSwipes: 4)
        XCTAssertEqual(elder.value as? String, "Selected")
        let home = self.tabButton(in: app, identifier: "home_tab", labels: ["Home"])
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        self.tapElement(home)
        self.selectHomeScript(in: app, script: "CIRTH")
        self.openSettings(in: app)
        let cirth = self.findElement(in: app, identifier: "settings_script_Cirth (Angerthas)", maxSwipes: 4)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: cirth)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func testBookmarkAndRemovalRefreshSavedAcrossTabReturns() {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let text = app.staticTexts["quoteText"].value as? String
        XCTAssertNotNil(text)
        let save = app.buttons["quote_save_button"]
        self.tapElement(save)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "Saved"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        let savedTab = self.tabButton(in: app, identifier: "saved_tab", labels: ["Saved"])
        self.tapElement(savedTab)
        let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "open_quote_")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        let originalIdentity = open.identifier
        let savedPassage = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text ?? "")).firstMatch
        XCTAssertTrue(savedPassage.exists)
        self.tapElement(open)
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, text)
        self.tapElement(app.buttons["quote_save_button"])
        let unsaved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Save"), object: app.buttons["quote_save_button"])
        XCTAssertEqual(XCTWaiter.wait(for: [unsaved], timeout: 5), .completed)
        self.tapElement(savedTab)
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons[originalIdentity])
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
    }

    func testDailyReminderSchedulesAndRetainsEnabledStateAcrossRelaunch() {
        let app = self.requireApp()
        self.openSettings(in: app)
        let toggle = self.reminderSwitch(in: app)
        self.tapElement(toggle)
        // This interaction runs only on the CI job's dedicated Simulator.
        // The system may already have authorization from an earlier normal interaction.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) {
            self.tapElement(allow)
        }
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        let relaunched = self.launchApp(extraEnvironment: ["UI_TEST_RESET_PERSISTENT_STORE": "0"])
        self.waitForQuoteCard(in: relaunched)
        self.tapElement(relaunched.buttons["quote_notifications_button"])
        XCTAssertTrue(relaunched.navigationBars["Notifications"].waitForExistence(timeout: 5))
        let reminder = self.reminderSwitch(in: relaunched)
        let active = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: reminder)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 5), .completed)
        XCTAssertTrue(relaunched.descendants(matching: .any)["daily_reminder_time"].exists)
        self.openSettings(in: relaunched)
        let restored = self.reminderSwitch(in: relaunched)
        let persisted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: restored)
        XCTAssertEqual(XCTWaiter.wait(for: [persisted], timeout: 5), .completed)
        XCTAssertFalse(relaunched.staticTexts["daily_reminder_error"].exists)
        self.tapElement(restored)
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: restored)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed)
        XCTAssertFalse(relaunched.staticTexts["daily_reminder_error"].exists)
    }

    private func reminderSwitch(in app: XCUIApplication) -> XCUIElement {
        let control = app.switches["daily_reminder_enabled"]
        for _ in 0 ..< 7 {
            if control.exists, control.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertTrue(control.isHittable)
        XCTAssertTrue(control.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        return control
    }

    func testInstalledPackAppearsInSearchAndOpensItsSourcedPassage() {
        let app = self.requireApp()
        self.tapElement(self.tabButton(in: app, identifier: "collections_tab", labels: ["Collections"]))
        let packs = self.findElement(in: app, identifier: "quote_packs_link", maxSwipes: 5)
        XCTAssertTrue(packs.exists)
        self.tapElement(packs)
        let havamal = self.findElement(in: app, identifier: "pack_havamal", maxSwipes: 4)
        XCTAssertTrue(havamal.exists)
        self.tapElement(havamal)
        let install = self.findElement(in: app, identifier: "install_pack_havamal", maxSwipes: 5)
        XCTAssertTrue(install.exists)
        self.tapElement(install)
        let installed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: install)
        XCTAssertEqual(XCTWaiter.wait(for: [installed], timeout: 5), .completed)
        self.tapElement(self.tabButton(in: app, identifier: "search_tab", labels: ["Search"]))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        // The Search tab requests focus. Tapping an active field can open the editing menu.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 1) {
            self.tapElement(search)
        }
        let query = "Within the gates ere a man shall go"
        search.typeText(query)
        let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", query), object: search)
        XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 5), .completed, "Search field contains \(search.value as? String ?? "no text")")

        let match = NSPredicate(format: "label CONTAINS %@", query)
        let result = app.cells.containing(match).firstMatch
        XCTAssertTrue(result.staticTexts.matching(match).firstMatch.waitForExistence(timeout: 5))
        let open = result.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "open_quote_")).firstMatch
        XCTAssertTrue(open.exists)
        self.tapElement(open)
        self.waitForQuoteCard(in: app)
        XCTAssertTrue((app.staticTexts["quoteText"].value as? String ?? "").contains(query))
        let source = self.findElement(in: app, identifier: "quote_source_button", maxSwipes: 5)
        XCTAssertTrue(source.exists)
        self.tapElement(source)
        XCTAssertTrue(app.descendants(matching: .any)["quote_source_sheet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Hávamál, stanza 1")).firstMatch.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Installed-pack-original-passage-provenance"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testCirthReferenceShowsTheNumberedCatalogWithItsNativeFont() {
        let app = self.requireApp()
        self.openSettings(in: app)
        let reference = self.findStaticText(in: app, text: "Rune Reference", maxSwipes: 5)
        XCTAssertTrue(reference.exists)
        self.tapElement(reference)
        XCTAssertTrue(app.navigationBars["Rune Reference"].waitForExistence(timeout: 5))
        self.selectScriptButton(in: app, script: "CIRTH")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Certh 1")).firstMatch.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-Cirth-numbered-reference-catalog"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testCirthShareUsesActualFontAndDisclosesCopyRequirements() {
        let app = self.requireApp()
        self.selectHomeScript(in: app, script: "CIRTH")
        let selectorAttachment = XCTAttachment(screenshot: app.screenshot())
        selectorAttachment.name = "Actual-Home-script-selector-with-Cirth"
        selectorAttachment.lifetime = .keepAlways
        self.add(selectorAttachment)
        let actions = self.findElement(in: app, identifier: "quote_actions_button", maxSwipes: 4)
        self.tapElement(actions)
        let share = app.buttons["Share Quote"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        self.tapElement(share)
        XCTAssertTrue(app.navigationBars["Share"].waitForExistence(timeout: 5))
        let guidance = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Copied text needs a compatible font")).firstMatch
        XCTAssertTrue(guidance.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-Cirth-share-private-use-guidance"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testLongAuthorKeepsTheReadingDockActionInsideTheViewport() {
        let app = self.requireApp()
        XCUIDevice.shared.orientation = .portrait
        self.waitForPortrait(in: app)
        defer {
            XCUIDevice.shared.orientation = .portrait
        }
        self.waitForQuoteCard(in: app)
        self.tapElement(app.buttons["quote_create_menu"])
        let choices = app.sheets["Create quote"]
        XCTAssertTrue(choices.waitForExistence(timeout: 5))
        self.tapElement(choices.buttons["New Quote"])
        let quote = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Enter your quote text...")).element(boundBy: 0)
        XCTAssertTrue(quote.waitForExistence(timeout: 5))
        self.tapElement(quote)
        quote.typeText("A real custom passage for a long attribution.")
        let author = app.textFields["Required"]
        self.tapElement(author)
        let attribution = String(repeating: "Extensive author attribution ", count: 30).trimmingCharacters(in: .whitespaces)
        author.typeText(attribution)
        self.tapElement(app.navigationBars["New Quote"].buttons["Save"])
        let viewQuote = app.buttons["View Quote"]
        XCTAssertTrue(viewQuote.waitForExistence(timeout: 5))
        self.tapElement(viewQuote)
        self.waitForQuoteCard(in: app)
        let dock = app.otherElements["home_accessory"]
        XCTAssertTrue(dock.waitForExistence(timeout: 5))
        XCTAssertTrue(dock.staticTexts["home_accessory_context"].label.contains(attribution))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-reading-dock-with-long-user-attribution"
        attachment.lifetime = .keepAlways
        self.add(attachment)
        XCTAssertTrue(app.frame.contains(dock.frame))
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let application = object as? XCUIApplication else { return false }
            let frame = application.frame
            return frame.width > frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 5), .completed)
        let landscapeDock = app.otherElements["home_accessory"]
        XCTAssertTrue(landscapeDock.staticTexts["home_accessory_context"].label.contains(attribution))
        let landscapeAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        landscapeAttachment.name = "Actual-long-attribution-dock-in-landscape"
        landscapeAttachment.lifetime = .keepAlways
        self.add(landscapeAttachment)
        let tabBar = app.tabBars.element(boundBy: 0)
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.count, 1)
        let geometry = XCTAttachment(string: "App: \(app.frame); dock: \(landscapeDock.frame); next: \(landscapeDock.buttons["home_accessory_next_quote"].frame); tabBar: \(tabBar.debugDescription)")
        geometry.name = "Actual-landscape-reading-dock-geometry"
        geometry.lifetime = .keepAlways
        self.add(geometry)
        XCTAssertTrue(app.frame.contains(landscapeDock.frame))
        XCTAssertLessThanOrEqual(landscapeDock.frame.maxY, tabBar.frame.minY)
        let next = landscapeDock.buttons["home_accessory_next_quote"]
        XCTAssertTrue(landscapeDock.frame.contains(next.frame))
        self.tapElement(next)
        self.waitForQuoteCard(in: app)
        XCTAssertTrue(app.staticTexts["Random"].waitForExistence(timeout: 5))
        self.restorePortrait(in: app)
    }

    func testQuoteRouteReturnsHomeFromPushedNotifications() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let passage = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        let save = app.buttons["quote_save_button"]
        self.tapElement(save)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "Saved"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)

        self.tapElement(app.buttons["quote_notifications_button"])
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 5))
        self.tapElement(self.tabButton(in: app, identifier: "saved_tab", labels: ["Saved"]))
        let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "open_quote_")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        self.tapElement(open)
        self.waitForQuoteCard(in: app)
        XCTAssertFalse(app.navigationBars["Notifications"].exists)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, passage)
    }

    private func restorePortrait(in app: XCUIApplication) {
        XCUIDevice.shared.orientation = .portrait
        self.waitForPortrait(in: app)
        let restored = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        restored.name = "Actual-live-reading-dock-restored-to-portrait"
        restored.lifetime = .keepAlways
        self.add(restored)
    }

    private func waitForPortrait(in app: XCUIApplication) {
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let application = object as? XCUIApplication else { return false }
            let frame = application.frame
            return frame.height > frame.width
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 5), .completed)
    }

}
