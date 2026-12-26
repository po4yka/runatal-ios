//
//  ScenePrivacyCover.swift
//  RunicQuotes
//
//  Created by Claude on 26.12.26.
//

import UIKit

/// Cover each window before UIKit saves its app switcher image, including presented sheets.
@MainActor
final class ScenePrivacyCover: NSObject {
    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(self.hideScene), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(self.showScene), name: UIScene.willEnterForegroundNotification, object: nil)
    }

    @objc private func hideScene(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        for window in scene.windows where !window.isHidden && window.rootViewController != nil {
            Self.cover(window)
        }
    }

    @objc private func showScene(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        for window in scene.windows { Self.uncover(window) }
    }

    private final class Cover: UIView {}

    static func cover(_ window: UIWindow) {
        let cover = window.subviews.compactMap { $0 as? Cover }.first ?? Cover()
        cover.frame = window.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = .systemBackground
        cover.accessibilityViewIsModal = true
        window.addSubview(cover)
    }

    static func uncover(_ window: UIWindow) {
        window.subviews.first { $0 is Cover }?.removeFromSuperview()
    }
}
