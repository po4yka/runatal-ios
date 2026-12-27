//
//  DynamicTypeSupportTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Combine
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
        @MainActor
        private final class AnimationTrace: ObservableObject {
            @Published var expanded = false
            var animation: Animation?
            var didUpdate = false
        }

        private struct AnimationProbe: View {
            @ObservedObject var trace: AnimationTrace
            let reduceMotion: Bool

            var body: some View {
                let expanded = self.trace.expanded
                let content = Color.blue
                    .frame(width: expanded ? 140 : 40, height: 44)
                    .transaction { transaction in
                        if expanded {
                            self.trace.animation = transaction.animation
                            self.trace.didUpdate = true
                        }
                    }
                return ReduceMotionModifier(animation: .linear(duration: 1), value: expanded)
                    .apply(to: content, reduceMotion: self.reduceMotion)
            }
        }

        @Test(arguments: [true, false])
        func reducedMotionOmitsTheReadingAnimation(reduceMotion: Bool) async throws {
            let trace = AnimationTrace()
            let host = await CoverageHost(AnimationProbe(trace: trace, reduceMotion: reduceMotion))
            defer { host.close() }
            _ = try #require(host.image())
            trace.expanded = true
            try #require(await TestSupport.eventually { trace.didUpdate })
            #expect(trace.animation == (reduceMotion ? nil : .linear(duration: 1)))
        }

        private struct ReadingEnvironmentProbe: View {
            private var settings = RunicQuotes.AccessibilitySettings()
            @Environment(\.accessibilityReduceMotion) private var reduceMotion
            @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

            var body: some View {
                Color.midGray1
                    .frame(
                        width: self.settings.isAccessibilitySize ? 120 : 60,
                        height: self.settings.shouldReduceAnimations == self.reduceMotion &&
                            self.settings.shouldReduceTransparency == self.reduceTransparency ? 44 : 22,
                    )
                    .reduceMotionSensitiveAnimation(.default, value: self.settings.isAccessibilitySize)
            }
        }

        @Test
        func accessibilitySettingsFollowTheMountedReadingEnvironment() throws {
            for size in [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5] {
                let probe = ReadingEnvironmentProbe().dynamicTypeSize(size)
                let image = try #require(ImageRenderer(content: probe).uiImage)
                #expect(image.size == CGSize(width: size.isAccessibilitySize ? 120 : 60, height: 44))
            }
        }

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
