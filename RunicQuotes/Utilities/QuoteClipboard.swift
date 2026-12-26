//
//  QuoteClipboard.swift
//  RunicQuotes
//
//  Created by Claude on 26.12.26.
//

import Accessibility
import Foundation
#if canImport(UIKit)
    import UIKit
    import UniformTypeIdentifiers
#elseif canImport(AppKit)
    import AppKit
#endif

@MainActor
enum QuoteClipboard {
    @discardableResult
    static func copy(_ text: String, isPersonal: Bool) -> Bool {
        #if canImport(UIKit)
            UIPasteboard.general.setItems(
                [[UTType.utf8PlainText.identifier: text]],
                options: self.options(isPersonal: isPersonal, now: .now),
            )
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setString(text, forType: .string) else {
                AccessibilityNotification.Announcement("Couldn’t copy the text").post()
                return false
            }
        #endif
        AccessibilityNotification.Announcement("Copied").post()
        return true
    }

    #if canImport(UIKit)
        static func options(isPersonal: Bool, now: Date) -> [UIPasteboard.OptionsKey: Any] {
            guard isPersonal else { return [:] }
            // Keep personal text on this device. Let the system expire only this item.
            return [.localOnly: true, .concealed: true, .expirationDate: now.addingTimeInterval(5 * 60)]
        }
    #endif
}
