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
        self.closeSettings(in: app)
        self.selectHomeScript(in: app, script: "CIRTH")
        self.openSettings(in: app)
        let cirth = self.findElement(in: app, identifier: "settings_script_Cirth (Angerthas)", maxSwipes: 4)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: cirth)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
    }

    func testBookmarkAndRemovalRefreshSavedAcrossTabReturns() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let text = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        self.saveCurrentPassage(in: app)
        self.openLibrary(in: app)
        let saved = app.segmentedControls["saved_tab"].buttons["Saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        self.tapElement(saved)
        let open = self.libraryRow(in: app, containing: text)
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        let originalIdentity = open.identifier
        self.tapElement(open)
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, text)
        let bookmark = app.buttons["quote_save_button"]
        self.tapElement(bookmark)
        let unsaved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Save"), object: bookmark)
        XCTAssertEqual(XCTWaiter.wait(for: [unsaved], timeout: 5), .completed)
        self.goBack(in: app)
        XCTAssertTrue(app.buttons["Browse library"].waitForExistence(timeout: 5))
        XCTAssertTrue(saved.isSelected)
        XCTAssertFalse(app.descendants(matching: .any)[originalIdentity].exists)
        self.tapElement(self.tabButton(in: app, identifier: "home_tab", labels: ["Read"]))
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(bookmark.label, "Save")
        self.openLibrary(in: app)
        XCTAssertTrue(app.buttons["Browse library"].waitForExistence(timeout: 5))
        self.tapElement(app.buttons["Browse library"])
        XCTAssertTrue(self.libraryRow(in: app, containing: "Cattle die").waitForExistence(timeout: 5))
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
        self.openSettings(in: relaunched)
        let restored = self.reminderSwitch(in: relaunched)
        XCTAssertTrue(relaunched.descendants(matching: .any)["daily_reminder_time"].waitForExistence(timeout: 5))
        let persisted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: restored)
        XCTAssertEqual(XCTWaiter.wait(for: [persisted], timeout: 5), .completed)
        XCTAssertFalse(relaunched.staticTexts["daily_reminder_error"].exists)
        self.tapElement(restored)
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: restored)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed)
        XCTAssertFalse(relaunched.staticTexts["daily_reminder_error"].exists)
    }

    func testInstalledPackAppearsInSearchAndOpensItsSourcedPassage() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        self.tapElement(app.buttons["library_collections_button"])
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
        let explore = app.descendants(matching: .any)["explore_pack_havamal"]
        XCTAssertTrue(explore.waitForExistence(timeout: 5))
        self.tapElement(explore)
        let query = "Within the gates ere a man shall go"
        let passage = self.libraryRow(in: app, containing: query)
        XCTAssertTrue(passage.waitForExistence(timeout: 5))
        let identity = passage.identifier
        for destination in ["explore_pack_havamal", "pack_havamal", "quote_packs_link", "library_collections_button"] {
            self.goBack(in: app)
            XCTAssertTrue(app.descendants(matching: .any)[destination].waitForExistence(timeout: 5))
        }
        self.searchLibrary(in: app, query: query)
        let open = self.libraryRow(in: app, containing: query)
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertEqual(open.identifier, identity)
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

}

extension LibraryInteractionUITests {
    func testCirthReferenceShowsTheNumberedCatalogWithItsNativeFont() {
        let app = self.requireApp()
        self.openRunes(in: app)
        self.selectScript(in: app, identifier: "rune_script_selector", script: "CIRTH")
        let first = app.descendants(matching: .any)["rune_cirth-erebor-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.contains("Certh 1"))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-Cirth-numbered-reference-catalog"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testCirthShareUsesActualFontAndDisclosesCopyRequirements() {
        let app = self.requireApp()
        self.selectHomeScript(in: app, script: "CIRTH")
        let reading = app.staticTexts["runic_text"]
        let namedRunes = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "Certh "), object: reading)
        XCTAssertEqual(XCTWaiter.wait(for: [namedRunes], timeout: 5), .completed)
        let selectorAttachment = XCTAttachment(screenshot: app.screenshot())
        selectorAttachment.name = "Actual-Home-script-selector-with-Cirth"
        selectorAttachment.lifetime = .keepAlways
        self.add(selectorAttachment)
        let share = app.buttons["quote_share_button"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        self.tapElement(share)
        XCTAssertTrue(app.navigationBars["Share"].waitForExistence(timeout: 5))
        let guidance = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Copied text needs a compatible font")).firstMatch
        XCTAssertTrue(guidance.exists)
        let preview = app.images["share_preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(preview.label.contains("Certh "))
        for id in ["share_copy", "share_save", "share_action"] {
            let action = app.buttons[id]
            XCTAssertTrue(action.isHittable, id)
            XCTAssertGreaterThanOrEqual(action.frame.height, 44, id)
            XCTAssertGreaterThanOrEqual(action.frame.width, 44, id)
        }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Actual-Cirth-share-private-use-guidance"
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    func testLongAuthorKeepsReadingActionsInsideTheViewport() {
        let app = self.requireApp()
        XCUIDevice.shared.orientation = .portrait
        self.waitForPortrait(in: app)
        defer {
            XCUIDevice.shared.orientation = .portrait
        }
        self.waitForQuoteCard(in: app)
        self.openLibrary(in: app)
        self.tapElement(app.buttons["quote_create_menu"])
        XCTAssertTrue(app.navigationBars["New Quote"].waitForExistence(timeout: 5))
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
        let authorText = app.staticTexts["authorText"]
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", attribution), object: authorText)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        self.assertActionsVisible(in: app, orientation: "portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let application = object as? XCUIApplication else { return false }
            let frame = application.frame
            return frame.width > frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 5), .completed)
        XCTAssertEqual(authorText.value as? String, attribution)
        self.assertActionsVisible(in: app, orientation: "landscape")
        self.tapElement(app.buttons["quote_next_button"])
        self.waitForQuoteCard(in: app)
        let random = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value ENDSWITH %@", ", Random"),
            object: app.descendants(matching: .any)["quote_collection_menu"],
        )
        XCTAssertEqual(XCTWaiter.wait(for: [random], timeout: 5), .completed)
        self.restorePortrait(in: app)
    }

    func testExpandingSavedSearchKeepsQueryAndCollection() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let saved = app.segmentedControls["saved_tab"].buttons["Saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        self.tapElement(saved)
        self.searchLibrary(in: app, query: "wander")
        let filter = app.descendants(matching: .any)["library_collection_filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        self.tapElement(filter)
        self.tapElement(app.buttons["Tolkien"])
        let expand = app.buttons["Include unsaved passages"]
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        self.tapElement(expand)
        XCTAssertTrue(self.libraryRow(in: app, containing: "wander").waitForExistence(timeout: 5))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "wander")
        XCTAssertEqual(filter.value as? String, "Tolkien")
        XCTAssertFalse(saved.isSelected)
    }

    func testSearchKeepsQueryAndCollectionAfterReturningFromSettingsAndPassage() {
        let app = self.requireApp()
        self.openLibrary(in: app)
        let query = "wander"
        self.searchLibrary(in: app, query: query)
        let filter = app.descendants(matching: .any)["library_collection_filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        self.tapElement(filter)
        let option = app.buttons["Tolkien"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        self.tapElement(option)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Tolkien"), object: filter)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        let row = self.libraryRow(in: app, containing: query)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let identity = row.identifier
        self.tapElement(row)
        self.waitForQuoteCard(in: app)
        let text = app.staticTexts["quoteText"].value as? String
        XCTAssertTrue(text?.contains(query) == true)
        self.openSettings(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["daily_reminder_enabled"].waitForExistence(timeout: 5))
        self.closeSettings(in: app)
        self.waitForQuoteCard(in: app)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, text)
        self.goBack(in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.identifier, identity)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, query)
        XCTAssertEqual(filter.value as? String, "Tolkien")
    }

    func testEraseNeedsConfirmationAndCancelPreservesTheDeletedQuote() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let text = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        self.tapElement(app.buttons["quote_actions_button"])
        self.tapElement(app.buttons["Delete quote"])
        self.tapElement(app.alerts["Delete quote?"].buttons["Delete"])
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", text),
            object: app.staticTexts["quoteText"],
        )
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        let undo = app.buttons["archive_undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(undo.isHittable)
        let library = self.tabButton(in: app, identifier: "search_tab", labels: ["Library"])
        XCTAssertFalse(undo.frame.intersects(library.frame))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Undo-above-library-tab"
        attachment.lifetime = .keepAlways
        self.add(attachment)
        self.openLibrary(in: app)
        self.tapElement(app.buttons["library_archive_button"])
        let erase = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "archive_erase_")).firstMatch
        XCTAssertTrue(erase.waitForExistence(timeout: 5))
        let id = erase.identifier
        let alert = app.alerts["Erase this quote permanently?"]
        self.tapElement(erase)
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", String(text.prefix(240)))).firstMatch.exists)
        self.tapElement(alert.buttons["Cancel"])
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5))
        self.tapElement(app.buttons[id])
        let confirm = alert.buttons.matching(identifier: "archive_confirm_erase").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "Erase")
        self.tapElement(confirm)
        XCTAssertTrue(app.staticTexts["Archive is empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[id].exists)
    }

    func testQuoteLinkDismissesSettingsAndReturnsToReadWithoutChangingDefaultScript() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let passage = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        self.saveCurrentPassage(in: app)
        self.openLibrary(in: app)
        self.tapElement(app.segmentedControls["saved_tab"].buttons["Saved"])
        let row = self.libraryRow(in: app, containing: passage)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let id = try XCTUnwrap(UUID(uuidString: String(row.identifier.dropFirst("open_quote_".count))))
        self.openSettings(in: app)
        let url = try XCTUnwrap(URL(string: "runicquotes://quote?id=\(id.uuidString)&script=Younger%20Futhark&mode=Daily&collection=All"))
        XCUIDevice.shared.system.open(url)
        XCTAssertTrue(app.buttons["settings_done"].waitForNonExistence(timeout: 5))
        self.waitForQuoteCard(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["quote_collection_menu"].exists)
        XCTAssertEqual(app.staticTexts["quoteText"].value as? String, passage)
        let script = app.descendants(matching: .any)["quote_script_selector"]
        let younger = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Younger Futhark"), object: script)
        XCTAssertEqual(XCTWaiter.wait(for: [younger], timeout: 5), .completed)
        self.openSettings(in: app)
        let elder = self.findElement(in: app, identifier: "settings_script_Elder Futhark", maxSwipes: 4)
        XCTAssertEqual(elder.value as? String, "Selected")
    }

    func testUnhideRestoresTheOriginalSavedPassage() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let text = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        self.saveCurrentPassage(in: app)
        self.tapElement(app.buttons["quote_actions_button"])
        self.tapElement(app.buttons["Hide in archive"])
        self.openLibrary(in: app)
        self.tapElement(app.segmentedControls["saved_tab"].buttons["Saved"])
        XCTAssertTrue(app.buttons["Browse library"].waitForExistence(timeout: 5))
        self.tapElement(app.buttons["library_archive_button"])
        let unhide = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "archive_restore_")).firstMatch
        XCTAssertTrue(unhide.waitForExistence(timeout: 5))
        XCTAssertEqual(unhide.label, "Unhide")
        let identifier = unhide.identifier.replacingOccurrences(of: "archive_restore_", with: "open_quote_")
        self.tapElement(unhide)
        XCTAssertTrue(app.staticTexts["Archive is empty"].waitForExistence(timeout: 5))
        self.goBack(in: app)
        let restored = self.libraryRow(in: app, containing: text)
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertEqual(restored.identifier, identifier)
    }
}

private extension LibraryInteractionUITests {
    func reminderSwitch(in app: XCUIApplication) -> XCUIElement {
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

    func saveCurrentPassage(in app: XCUIApplication) {
        let bookmark = app.buttons["quote_save_button"]
        self.tapElement(bookmark)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Remove from Saved"), object: bookmark)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
    }

    func libraryRow(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@", "open_quote_", text,
        )).firstMatch
    }

    func goBack(in app: XCUIApplication) {
        let back = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        self.tapElement(back)
    }

    func searchLibrary(in app: XCUIApplication, query: String) {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        self.tapElement(search)
        search.typeText(query)
        let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", query), object: search)
        XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 5), .completed)
        search.typeText("\n")
    }

    func assertActionsVisible(in app: XCUIApplication, orientation: String) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.count, 1)
        for identifier in ["quote_save_button", "quote_share_button", "quote_inspect_button", "quote_next_button"] {
            let action = app.buttons[identifier]
            XCTAssertTrue(action.waitForExistence(timeout: 5))
            XCTAssertTrue(app.frame.contains(action.frame), "\(identifier) should stay in \(app.frame)")
            XCTAssertLessThanOrEqual(action.frame.maxY, tabBar.frame.minY)
            XCTAssertTrue(action.isHittable)
        }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Actual-long-attribution-\(orientation)"
        attachment.lifetime = .keepAlways
        self.add(attachment)
        let geometry = XCTAttachment(string: "App \(app.frame), next \(app.buttons["quote_next_button"].frame), tab bar \(tabBar.frame)")
        geometry.name = "Actual-\(orientation)-reading-actions-geometry"
        geometry.lifetime = .keepAlways
        self.add(geometry)
    }

    func restorePortrait(in app: XCUIApplication) {
        XCUIDevice.shared.orientation = .portrait
        self.waitForPortrait(in: app)
        let restored = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        restored.name = "Actual-reading-actions-restored-to-portrait"
        restored.lifetime = .keepAlways
        self.add(restored)
    }

    func waitForPortrait(in app: XCUIApplication) {
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let application = object as? XCUIApplication else { return false }
            let frame = application.frame
            return frame.height > frame.width
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 5), .completed)
    }

}

extension LibraryInteractionUITests {
    func testDeletingSearchResultReturnsToSameQueryAndUndoRestoresIt() throws {
        let app = self.requireApp()
        self.waitForQuoteCard(in: app)
        let text = try XCTUnwrap(app.staticTexts["quoteText"].value as? String)
        self.openLibrary(in: app)
        let query = String(text.prefix(30))
        self.searchLibrary(in: app, query: query)
        let row = self.libraryRow(in: app, containing: query)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let id = row.identifier
        self.tapElement(row)
        self.waitForQuoteCard(in: app)
        self.tapElement(app.buttons["quote_actions_button"])
        self.tapElement(app.buttons["Delete quote"])
        self.tapElement(app.alerts["Delete quote?"].buttons["Delete"])
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, query)
        XCTAssertTrue(row.waitForNonExistence(timeout: 3))
        self.tapElement(app.buttons["Undo"])
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.identifier, id)
    }
}
