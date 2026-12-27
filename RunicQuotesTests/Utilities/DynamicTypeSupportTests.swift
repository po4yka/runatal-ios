//
//  DynamicTypeSupportTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

@testable import RunicQuotes
import SwiftUI
import Testing

@MainActor
@Suite(.tags(.utility))
struct DynamicTypeSupportTests {
    @Test
    func runicDesignBoundsApplyBeforeSystemTextStyleScaling() {
        let body = RunicDynamicTypeModifier(script: .elder, font: .noto, textStyle: .body, minSize: 12, maxSize: 30)
        let smallTitle = RunicDynamicTypeModifier(script: .cirth, font: .cirth, textStyle: .title, minSize: 12, maxSize: 24)
        let enlargedCaption = RunicDynamicTypeModifier(script: .younger, font: .babelstone, textStyle: .caption, minSize: 18, maxSize: 30)
        #expect(body.basePointSize == 17)
        #expect(smallTitle.basePointSize == 24)
        #expect(enlargedCaption.basePointSize == 18)
    }

    @Test
    func eachTextStyleUsesItsUnscaledDesignSizeBeforeClamping() {
        let sizes: [(Font.TextStyle, CGFloat)] = [
            (.largeTitle, 34), (.title, 28), (.title2, 22), (.title3, 20), (.headline, 17),
            (.body, 17), (.callout, 16), (.subheadline, 15), (.footnote, 13), (.caption, 12), (.caption2, 11),
        ]
        for (style, size) in sizes {
            let modifier = RunicDynamicTypeModifier(script: .elder, font: .noto, textStyle: style, minSize: 10, maxSize: 40)
            #expect(modifier.basePointSize == size)
        }
    }

    #if os(iOS)
        @Test
        func accessibilityTextWrapsAtCompactWidthWithoutTruncatingThePassage() throws {
            func height(_ size: DynamicTypeSize, lines: Int) throws -> CGFloat {
                let text = Array(repeating: "ᚠᚢᚦᚨᚱᚲ", count: lines).joined(separator: "\n")
                let view = Text(text)
                    .runicTextStyle(script: .elder, font: .noto)
                    .dynamicTypeSize(size)
                    .frame(width: 300)
                    .fixedSize(horizontal: false, vertical: true)
                return try #require(ImageRenderer(content: view).uiImage).size.height
            }
            let regular = try height(.large, lines: 1)
            let accessible = try height(.accessibility5, lines: 1)
            #expect(accessible > regular)
            #expect(try height(.accessibility5, lines: 4) > 3 * accessible)
        }
    #endif
}
