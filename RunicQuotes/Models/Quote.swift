//
//  Quote.swift
//  RunicQuotes
//
//  Created by Claude on 30.09.25.
//

import Foundation
import SwiftData

/// Represents an inspirational quote with its runic transliterations
@Model
final class Quote {
    /// Unique identifier
    @Attribute(.unique) var id: UUID

    /// Stable built-in catalog identity; absent on user-created and legacy rows.
    @Attribute(.unique) var builtInID: String?

    /// Original Latin text of the quote
    var textLatin: String

    /// Author of the quote
    var author: String

    /// Optional source (book, speech, etc.)
    var source: String?

    /// Explicit collection membership loaded from seed data.
    var collectionRaw: String?

    /// Precomputed Elder Futhark transliteration (optional, computed on demand if nil)
    var runicElder: String?

    /// Precomputed Younger Futhark transliteration (optional, computed on demand if nil)
    var runicYounger: String?

    /// Precomputed Cirth transliteration (optional, computed on demand if nil)
    var runicCirth: String?

    /// Completed version of the generated-rune data migration; custom strings are never recomputed.
    var runicTransliterationVersion: Int?

    /// Explicit font encoding for Cirth; nil identifies records predating encoding metadata.
    var cirthEncodingRaw: String?

    /// Per-quote maintenance receipt: an unavailable result is also a completed attempt for this source/version.
    var translationBackfillSignature: String?
    var translationBackfillSourceText: String?

    /// Original user-saved translation artifact metadata, retained independently from replaceable runtime cache.
    var storedTranslationMetadataData: Data?
    /// The Studio script and method the reader explicitly saved.
    var savedScriptRaw: String?
    var savedAsTransliteration: Bool?
    /// Identifies one trip to the archive, even if two deletions have the same timestamp.
    var deletionID: UUID?
    /// Retain the original IDs of overlapping pack imports without listing the passage twice.
    var catalogAlias: UUID?

    /// Timestamp when the quote was created
    var createdAt: Date

    /// True for user-created quotes and edited catalog content.
    var isUserGenerated: Bool

    /// A legacy row without confirmed catalog provenance may contain the reader's own words.
    var isPersonal: Bool {
        self.isUserGenerated || self.builtInID == nil
    }

    /// Whether the quote is hidden from the main feed.
    var isHidden: Bool

    /// Whether the quote is soft-deleted (moved to archive trash).
    @Attribute(originalName: "isDeleted") var isSoftDeleted: Bool

    /// Timestamp when the quote was soft-deleted (for 30-day auto-purge).
    var deletedAt: Date?

    /// Initialize a new quote
    /// - Parameters:
    ///   - textLatin: The original Latin text
    ///   - author: The author of the quote
    ///   - collection: Collection membership for faster browsing
    ///   - isUserGenerated: Whether this is user-generated content (default: false)
    init(
        textLatin: String,
        author: String,
        collection: QuoteCollection = .motivation,
        isUserGenerated: Bool = false,
    ) {
        self.id = UUID()
        self.textLatin = textLatin
        self.author = author
        self.collectionRaw = collection.rawValue
        self.isUserGenerated = isUserGenerated
        self.isHidden = false
        self.isSoftDeleted = false
        self.deletedAt = nil
        self.createdAt = Date()

        // Runic translations will be computed on demand or during seeding
        self.runicElder = nil
        self.runicYounger = nil
        self.runicCirth = nil
        self.runicTransliterationVersion = 3
        self.cirthEncodingRaw = "CIRTH_CSUR_V1"
    }

    /// Collection membership for this quote.
    var collection: QuoteCollection {
        get {
            QuoteCollection(rawValue: self.collectionRaw ?? "") ?? .motivation
        }
        set {
            self.collectionRaw = newValue.rawValue
        }
    }

    /// Get the runic text for a specific script
    /// - Parameter script: The runic script to use
    /// - Returns: The transliterated text, or nil if not yet computed
    func runicText(for script: RunicScript) -> String? {
        switch script {
        case .elder:
            self.runicElder
        case .younger:
            self.runicYounger
        case .cirth:
            self.runicCirth
        }
    }

    /// Set the runic text for a specific script
    /// - Parameters:
    ///   - text: The transliterated text
    ///   - script: The runic script
    func setRunicText(_ text: String, for script: RunicScript) {
        switch script {
        case .elder:
            self.runicElder = text
        case .younger:
            self.runicYounger = text
        case .cirth:
            self.runicCirth = text
        }
    }
}

/// Extension for preview and testing
extension Quote {
    /// Create a sample quote for previews
    static var sample: Quote {
        Quote(
            textLatin: "The only way out is through.",
            author: "Robert Frost",
            collection: .motivation,
        )
    }

    /// Create multiple sample quotes
    static var samples: [Quote] {
        [
            Quote(textLatin: "The only way out is through.", author: "Robert Frost", collection: .motivation),
            Quote(textLatin: "Not all those who wander are lost.", author: "J.R.R. Tolkien", collection: .tolkien),
            Quote(textLatin: "Fortune favors the bold.", author: "Virgil", collection: .stoic),
        ]
    }
}
