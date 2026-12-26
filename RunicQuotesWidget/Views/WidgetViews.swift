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
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        if let snapshot = self.entry.snapshot.forDisplay(redactingPersonal: !self.redactionReasons.isEmpty) {
            WidgetReadingView(entry: snapshot, family: self.family)
                .widgetURL(snapshot.destination.url)
        } else {
            // Keep the original VoiceOver label and passage URL out of the redacted view.
            Text("Runatal")
                .widgetURL(DeepLink.openApp.url)
        }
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
