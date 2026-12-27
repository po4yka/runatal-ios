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
        ) { entry in
            RunicQuoteWidgetEntryView(entry: entry)
                .privacySensitive(entry.snapshot.quote?.isPersonal == true)
                .containerBackground(for: .widget) {
                    WidgetBackgroundView(entry: entry)
                }
        }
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
}

/// Adaptive widget background using colorScheme
private struct WidgetBackgroundView: View {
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
