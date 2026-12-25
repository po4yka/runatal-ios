//
//  AppThemePalette.swift
//  RunicQuotes
//
//  Created by Claude on 13.02.26.
//

import SwiftUI

/// Theme-driven visual tokens used by the app and widget.
struct AppThemePalette {
    let background: Color
    let groupedBG: Color
    let textPrimary: Color
    let textSecondary: Color
    let accent: Color
    let separator: Color
    let error: Color

    var runeText: Color { self.textPrimary }

    static func themed(_ theme: AppTheme, for colorScheme: ColorScheme) -> AppThemePalette {
        switch (theme, colorScheme) {
        case (.obsidian, .dark):
            self.obsidianDark
        case (.obsidian, .light):
            self.obsidianLight
        case (.parchment, .dark):
            self.parchmentDark
        case (.parchment, .light):
            self.parchmentLight
        case (.nordicDawn, .dark):
            self.nordicDawnDark
        case (.nordicDawn, .light):
            self.nordicDawnLight
        @unknown default:
            self.obsidianDark
        }
    }

    private static let obsidianLight = paper((0xF7F4EA, 0xEAE9DF), ink: (0x192B28, 0x53615B), accent: 0x9B402A, rule: 0xD6D5C9)
    private static let obsidianDark = paper((0x14221F, 0x20332D), ink: (0xF2EFE4, 0xAFBEB6), accent: 0xF29B79, rule: 0x3C4E47, dark: true)
    private static let parchmentLight = paper((0xF6EDD9, 0xEBDFC7), ink: (0x39291F, 0x695540), accent: 0x853D22, rule: 0xD4C6AE)
    private static let parchmentDark = paper((0x281F19, 0x392F25), ink: (0xF8EBD2, 0xCDBBA4), accent: 0xF5B47C, rule: 0x554739, dark: true)
    private static let nordicDawnLight = paper((0xF0F4F3, 0xE0EAE9), ink: (0x182F3C, 0x495F68), accent: 0x206276, rule: 0xC4D4D6)
    private static let nordicDawnDark = paper((0x14212D, 0x22333F), ink: (0xEBF3F3, 0xB4C2CA), accent: 0x89CDDA, rule: 0x3C505D, dark: true)

    private static func paper(_ fill: (base: UInt32, inset: UInt32), ink: (primary: UInt32, muted: UInt32), accent: UInt32, rule: UInt32, dark: Bool = false) -> Self {
        Self(
            background: Color(hex: fill.base),
            groupedBG: Color(hex: fill.inset),
            textPrimary: Color(hex: ink.primary),
            textSecondary: Color(hex: ink.muted),
            accent: Color(hex: accent),
            separator: Color(hex: rule),
            error: Color(hex: dark ? 0xFFACA1 : 0x982E29),
        )
    }
}

extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}

extension AppTheme {
    var palette: AppThemePalette {
        AppThemePalette.themed(self, for: .dark)
    }
}
