//
//  SourceLink.swift
//  RunicQuotes
//
//  Created by Claude on 26.12.26.
//

import Foundation

/// Apply the same policy to catalog links, saved evidence and user-entered citations.
enum SourceLink {
    static func url(_ raw: String) -> URL? {
        guard let url = URL(string: raw, encodingInvalidCharacters: false),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}
