//
//  DeepLink.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation

/// Deep link URLs shared between the widget and the app.
enum DeepLink: Equatable {
    case openApp
    case openQuote(id: UUID, script: RunicScript, mode: WidgetMode, collection: QuoteCollection)
    case openDailyQuote(script: RunicScript?)
    case openSettings
    case nextQuote

    var url: URL {
        switch self {
        case .openApp:
            guard let url = URL(string: "\(AppConstants.urlScheme)://") else {
                preconditionFailure("Invalid hardcoded URL scheme")
            }
            return url

        case .openQuote(let id, let script, let mode, let collection):
            var components = URLComponents()
            components.scheme = AppConstants.urlScheme
            components.host = "quote"
            components.queryItems = [
                URLQueryItem(name: "id", value: id.uuidString),
                URLQueryItem(name: "script", value: script.rawValue),
                URLQueryItem(name: "mode", value: mode.rawValue),
                URLQueryItem(name: "collection", value: collection.rawValue),
            ]

            guard let url = components.url else {
                preconditionFailure("Failed to construct quote deep link")
            }
            return url

        case .openDailyQuote(let script):
            var components = URLComponents()
            components.scheme = AppConstants.urlScheme
            components.host = "daily"
            components.queryItems = script.map { [URLQueryItem(name: "script", value: $0.rawValue)] }
            guard let url = components.url else { preconditionFailure("Invalid daily quote URL") }
            return url

        case .openSettings:
            guard let url = URL(string: "\(AppConstants.urlScheme)://settings") else {
                preconditionFailure("Invalid settings URL")
            }
            return url

        case .nextQuote:
            guard let url = URL(string: "\(AppConstants.urlScheme)://next") else {
                preconditionFailure("Invalid next-quote URL")
            }
            return url
        }
    }

    static func from(url: URL) -> DeepLink? {
        // Only accept the routes we publish. No route contains free-form text.
        guard url.absoluteString.utf8.count <= 512, url.baseURL == nil,
              url.scheme == AppConstants.urlScheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.user == nil, components.password == nil, components.port == nil,
              components.percentEncodedPath.isEmpty, components.fragment == nil else { return nil }
        if url == self.openApp.url { return .openApp }
        guard let route = components.percentEncodedHost, !route.isEmpty,
              url.absoluteString.split(separator: "?", maxSplits: 1).first == "\(AppConstants.urlScheme)://\(route)",
              components.percentEncodedQuery != "" else { return nil }

        var parameters: [String: String] = [:]
        for item in components.queryItems ?? [] {
            guard let value = item.value, !value.isEmpty, parameters[item.name] == nil else { return nil }
            parameters[item.name] = value
        }

        switch route {
        case "quote":
            return self.quoteRoute(parameters)
        case "daily" where parameters.isEmpty:
            return .openDailyQuote(script: nil)
        case "daily" where parameters.count == 1:
            guard let script = parameters["script"].flatMap(RunicScript.init(rawValue:)) else { return nil }
            return .openDailyQuote(script: script)
        case "settings" where parameters.isEmpty:
            return .openSettings
        case "next" where parameters.isEmpty:
            return .nextQuote
        default:
            return nil
        }
    }

    private static func quoteRoute(_ parameters: [String: String]) -> DeepLink? {
        guard parameters.keys.allSatisfy({ ["id", "script", "mode", "collection"].contains($0) }),
              let id = parameters["id"].flatMap(UUID.init(uuidString:)),
              let script = parameters["script"].flatMap(RunicScript.init(rawValue:)),
              let collection = parameters["collection"].flatMap(QuoteCollection.init(rawValue:)),
              let mode = WidgetMode(rawValue: parameters["mode"] ?? WidgetMode.daily.rawValue) else { return nil }
        return .openQuote(id: id, script: script, mode: mode, collection: collection)
    }
}
