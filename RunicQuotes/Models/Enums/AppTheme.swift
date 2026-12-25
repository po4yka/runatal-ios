//
//  AppTheme.swift
//  RunicQuotes
//
//  Created by Claude on 13.02.26.
//

import Foundation

/// Visual theme options for the app and widget.
enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case obsidian = "Obsidian"
    case parchment = "Parchment"
    case nordicDawn = "Nordic Dawn"

    var id: String {
        rawValue
    }

    var displayName: String {
        rawValue
    }

    var description: String {
        switch self {
        case .obsidian:
            "Pine ink and a terracotta sun"
        case .parchment:
            "Warm ivory and burnt sienna"
        case .nordicDawn:
            "Blue slate and sea glass"
        }
    }
}
