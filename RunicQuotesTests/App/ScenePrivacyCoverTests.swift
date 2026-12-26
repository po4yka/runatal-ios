//
//  ScenePrivacyCoverTests.swift
//  RunicQuotes
//
//  Created by Claude on 26.12.26.
//

#if os(iOS)
    @testable import RunicQuotes
    import Testing
    import UIKit

    @MainActor
    @Suite(.serialized, .tags(.utility))
    struct ScenePrivacyCoverTests {
        @Test
        func coverHidesPresentedContentAndRestoresOnlyItsOwnWindow() throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let first = UIWindow(windowScene: scene)
            let second = UIWindow(windowScene: scene)
            let content = UILabel()
            content.text = "Private draft"
            first.addSubview(content)
            let originalCount = first.subviews.count
            ScenePrivacyCover.cover(first)
            ScenePrivacyCover.cover(first)
            ScenePrivacyCover.cover(second)
            let cover = try #require(first.subviews.last)
            #expect(cover !== content)
            #expect(cover.frame == first.bounds)
            #expect(cover.backgroundColor?.cgColor.alpha == 1)
            #expect(cover.accessibilityViewIsModal)
            #expect(first.subviews.count == originalCount + 1)
            ScenePrivacyCover.uncover(second)
            #expect(cover.superview === first)
            ScenePrivacyCover.uncover(first)
            #expect(first.subviews.last === content)
            #expect(first.subviews.count == originalCount)
        }
    }
#endif
