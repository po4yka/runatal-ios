//
//  DesignTokens.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

// MARK: - Design Tokens

enum DesignTokens {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum CornerRadius {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 18
    }

    enum Typography {
        static let pageTitle = Font.system(.title2, design: .serif).weight(.semibold)
        static let sectionTitle = Font.system(.title3, design: .serif).weight(.semibold)
        static let bodyEmphasis = Font.body.weight(.semibold)
        static let callout = Font.callout
        static let metadata = Font.footnote.weight(.medium)
    }
}
