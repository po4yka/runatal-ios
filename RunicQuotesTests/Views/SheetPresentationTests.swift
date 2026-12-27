//
//  SheetPresentationTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

@testable import RunicQuotes
import Testing

@Suite(.tags(.viewModel))
struct SheetPresentationTests {
    @Test
    func reopeningTheSameReadingCreatesANewPresentationWithoutChangingItsContents() {
        let result = TestSupport.makeTranslationResult()
        let current = SheetPresentation(result)
        let redisplayed = current
        let reopened = SheetPresentation(result)
        #expect(redisplayed.id == current.id)
        #expect(reopened.id != current.id)
        #expect(reopened.value.glyphOutput == current.value.glyphOutput)
        #expect(reopened.value.evidenceTier == result.evidenceTier)
    }

    @Test
    func laterEditsDoNotChangeAnOpenShareSheet() {
        var items: [Any] = ["The wolf", "Reader"]
        let sheet = SheetPresentation(items)
        items[0] = "A new reading"
        #expect(sheet.value as? [String] == ["The wolf", "Reader"])
        #expect(SheetPresentation(items).value as? [String] == ["A new reading", "Reader"])
    }
}
