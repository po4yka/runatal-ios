//
//  WidgetViews.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.25.
//

import SwiftUI
import WidgetKit

struct RunicQuoteWidgetEntryView: View {
    let entry: RunicQuoteEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetReadingView(entry: self.entry.snapshot, family: self.family)
            .widgetURL(self.destination)
    }

    private var destination: URL {
        guard self.entry.snapshot.status == .quote, let quote = self.entry.snapshot.quote else {
            return DeepLink.openApp.url
        }
        return DeepLink.openQuote(
            id: quote.id,
            script: self.entry.snapshot.script,
            mode: self.entry.snapshot.widgetMode,
            collection: self.entry.snapshot.collection,
        ).url
    }

}

#Preview(as: .systemSmall) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}

#Preview(as: .systemMedium) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}

#Preview(as: .systemLarge) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}

#Preview(as: .accessoryCircular) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}

#Preview(as: .accessoryRectangular) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}

#Preview(as: .accessoryInline) {
    RunicQuoteWidget()
} timeline: {
    RunicQuoteEntry.placeholder()
}
