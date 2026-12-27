//
//  SheetPresentation.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

import Foundation

/// Each presentation keeps its own snapshot, even when the reader opens the same result again.
struct SheetPresentation<Value>: Identifiable {
    let id: UUID
    let value: Value

    init(_ value: Value) {
        self.id = UUID()
        self.value = value
    }
}
