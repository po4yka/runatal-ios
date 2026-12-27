//
//  CoverageHost.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    import SwiftUI
    import Testing
    import UIKit

    /// Mount a real SwiftUI hierarchy in the test app without replacing its root window.
    @MainActor
    final class CoverageHost {
        private final class Controller<Content: View>: UIHostingController<Content> {
            private(set) var appeared = false

            override func viewDidAppear(_ animated: Bool) {
                super.viewDidAppear(animated)
                self.appeared = true
            }
        }

        private let window: UIWindow

        var alert: UIAlertController? {
            self.window.rootViewController?.presentedViewController as? UIAlertController
        }

        var presented: UIViewController? {
            self.window.rootViewController?.presentedViewController
        }

        func image() -> UIImage? {
            self.window.layoutIfNeeded()
            var rendered = false
            let image = UIGraphicsImageRenderer(bounds: self.window.bounds).image { _ in
                rendered = self.window.drawHierarchy(in: self.window.bounds, afterScreenUpdates: true)
            }
            return rendered ? image : nil
        }

        init(_ view: some View) async {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
                preconditionFailure("A hosted iOS test needs a window scene.")
            }
            self.window = UIWindow(windowScene: scene)
            let controller = Controller(rootView: view.environment(\.accessibilityEnabled, true))
            self.window.rootViewController = controller
            self.window.isHidden = false
            self.window.layoutIfNeeded()
            // Closing the window before UIKit completes its first transition can unbalance appearance callbacks.
            #expect(await TestSupport.eventually(timeout: .seconds(5)) { controller.appeared })
        }

        func close() {
            self.presented?.dismiss(animated: false)
            self.window.isHidden = true
            self.window.rootViewController = nil
        }

        func contains(_ name: String) -> Bool {
            self.element(name) != nil
        }

        @discardableResult
        func tap(_ name: String) -> Bool {
            self.element(name)?.accessibilityActivate() == true
        }

        func shows(_ name: String) async -> Bool {
            await TestSupport.eventually { self.contains(name) }
        }

        private func element(_ name: String) -> NSObject? {
            self.window.layoutIfNeeded()
            var visited = Set<ObjectIdentifier>()
            var pending: [NSObject] = [window]
            while let item = pending.popLast() {
                guard visited.insert(ObjectIdentifier(item)).inserted else { continue }
                if let view = item as? UIView {
                    guard !view.isHidden else { continue }
                    pending.append(contentsOf: view.subviews)
                }
                if (item as? UIAccessibilityIdentification)?.accessibilityIdentifier == name || item.accessibilityLabel == name {
                    return item
                }
                if let elements = item.accessibilityElements as? [NSObject] {
                    pending.append(contentsOf: elements)
                }
                let count = item.accessibilityElementCount()
                guard count > 0, count != NSNotFound else { continue }
                for index in 0 ..< count {
                    if let child = item.accessibilityElement(at: index) as? NSObject {
                        pending.append(child)
                    }
                }
            }
            return nil
        }
    }
#endif
