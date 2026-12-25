//
//  AppTab.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

/// Tab destinations for the main tab bar.
enum AppTab: String, Codable, CaseIterable, Identifiable {
    case home
    case search
    case studio
    case runes

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .home: "Read"
        case .search: "Library"
        case .studio: "Studio"
        case .runes: "Runes"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "book"
        case .search: "books.vertical"
        case .studio: "pencil.line"
        case .runes: "character.book.closed"
        }
    }

    var accessibilityID: String {
        "\(rawValue)_tab"
    }
}

struct LibraryPassage: Hashable {
    let id: UUID
}
