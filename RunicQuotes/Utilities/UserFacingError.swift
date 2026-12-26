//
//  UserFacingError.swift
//  RunicQuotes
//
//  Created by Claude on 26.12.26.
//

import Foundation

/// Only opt in if every case uses app copy and has no raw system or user data.
protocol UserFacingError: LocalizedError {}

extension Error {
    var userMessage: String {
        if let message = (self as? any UserFacingError)?.errorDescription { return message }
        if let error = self as? CocoaError, error.code == .fileWriteOutOfSpace {
            return "Free up space on your device and try again."
        }
        return "The operation could not be completed. Please try again."
    }
}
