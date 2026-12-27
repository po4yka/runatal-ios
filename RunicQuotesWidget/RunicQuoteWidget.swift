//
//  RunicQuoteWidget.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.25.
//

import SwiftUI
import WidgetKit

/// Main widget definition with AppIntent configuration
struct RunicQuoteWidget: Widget {
    let kind = AppConstants.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: self.kind,
            intent: RunicQuoteConfigurationIntent.self,
            provider: QuoteTimelineProvider(),
            content: Self.content,
        )
        .configurationDisplayName("Runatal")
        .description("Read a passage in Elder Futhark, Younger Futhark or Cirth.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }

    static func content(for entry: RunicQuoteEntry) -> some View {
        RunicQuoteWidgetEntryView(entry: entry)
            .privacySensitive(entry.snapshot.quote?.isPersonal == true)
            .containerBackground(for: .widget) {
                WidgetBackgroundView(entry: entry)
            }
    }
}

/// Adaptive widget background using colorScheme
struct WidgetBackgroundView: View {
    let entry: RunicQuoteEntry
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = AppThemePalette.themed(self.entry.snapshot.theme, for: self.colorScheme)
        palette.background
    }
}

/// Widget bundle
#if !WIDGET_TESTING
    @main
#endif
struct RunicQuotesWidgetBundle: WidgetBundle {
    var body: some Widget {
        RunicQuoteWidget()
    }
}
