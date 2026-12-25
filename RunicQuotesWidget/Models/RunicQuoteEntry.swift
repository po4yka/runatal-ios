//
//  RunicQuoteEntry.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.25.
//

import SwiftUI
import WidgetKit

/// Timeline entry for the widget
struct RunicQuoteEntry: TimelineEntry {
    let snapshot: WidgetTimelineEntryData
    var date: Date { self.snapshot.date }

    /// Create a placeholder entry for widget previews
    static func placeholder() -> RunicQuoteEntry {
        RunicQuoteEntry(
            snapshot: WidgetTimelineEntryData(
                status: .preview,
                date: Date(),
                quote: .sample,
                script: .elder,
                font: .noto,
                theme: .obsidian,
                widgetMode: .daily,
                widgetStyle: .runeFirst,
                showsDecorativeGlyphs: true,
            ),
        )
    }

}
