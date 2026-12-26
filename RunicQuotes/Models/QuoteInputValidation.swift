//
//  QuoteInputValidation.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation

enum QuoteInputValidation {
    /// A single extended grapheme can contain arbitrarily many combining marks.
    /// Leave room for multi-scalar emoji but bound work before rendering or persistence.
    static func sizeError(_ value: String, limit: Int = AppConstants.maxQuoteLength) -> QuoteInputError? {
        if value.utf8.count > limit * 32 { return .inputTooLarge }
        return value.count > limit ? .textTooLong : nil
    }

    static func validate(text: String, author: String, source: String?, collection: QuoteCollection) throws {
        if let error = sizeError(text) { throw error }
        if self.sizeError(author) != nil { throw QuoteInputError.authorTooLong }
        if let source, sizeError(source) != nil { throw QuoteInputError.sourceTooLong }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw QuoteInputError.emptyText }
        guard !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw QuoteInputError.emptyAuthor }
        guard collection != .all else { throw QuoteInputError.invalidCollection }
    }
}

enum QuoteInputError: UserFacingError {
    case emptyText
    case textTooLong
    case inputTooLarge
    case authorTooLong
    case sourceTooLong
    case emptyAuthor
    case invalidCollection

    var errorDescription: String? {
        switch self {
        case .emptyText: "Quote text is required."
        case .textTooLong: "Quote text must be at most \(AppConstants.maxQuoteLength) characters. Your text has been preserved."
        case .inputTooLarge: "This text contains too much data. Shorten it or remove repeated combining marks."
        case .authorTooLong: "The author name is too long. Shorten it and try again."
        case .sourceTooLong: "The source is too long. Shorten it and try again."
        case .emptyAuthor: "Author name is required."
        case .invalidCollection: "Choose a quote collection. All is a library filter."
        }
    }
}

enum TranslationInputError: UserFacingError {
    case textTooLong

    static func sizeError(_ text: String) -> String? {
        guard let error = QuoteInputValidation.sizeError(text, limit: AppConstants.maxTranslationInputLength) else { return nil }
        return error == .textTooLong ? Self.textTooLong.userMessage : error.userMessage
    }

    var errorDescription: String? {
        "Translation input must be at most \(AppConstants.maxTranslationInputLength) characters. Your text has been preserved."
    }
}
