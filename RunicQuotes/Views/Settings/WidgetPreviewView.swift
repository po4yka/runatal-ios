//
//  WidgetPreviewView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

#if os(iOS)
    import SwiftData
    import SwiftUI
    import WidgetKit

    /// Show the same SwiftUI content as the extension using one real passage for all sizes.
    struct WidgetPreviewView: View {
        @ObservedObject var viewModel: SettingsViewModel
        @EnvironmentObject private var appearance: ReadingAppearanceController
        @Environment(\.colorScheme) private var scheme
        @Environment(\.runicTheme) private var theme
        @Query(filter: #Predicate<Quote> { !$0.isSoftDeleted && !$0.isHidden }, sort: \Quote.createdAt)
        private var quotes: [Quote]

        private var palette: AppThemePalette { .themed(self.theme, for: self.scheme) }

        private var snapshot: WidgetTimelineEntryData {
            let record = self.quotes.first.map { QuoteRecord(from: $0) }
            let quote = record.map { QuoteData(from: $0, presentation: self.appearance.presentation(for: $0), script: self.appearance.script) }
            return WidgetTimelineEntryData(
                status: quote == nil ? .emptyLibrary : .preview,
                date: .now,
                quote: quote,
                script: self.appearance.script,
                font: self.appearance.font,
                theme: self.theme,
                widgetMode: self.viewModel.state.widgetMode,
                widgetStyle: self.viewModel.state.widgetStyle,
                showsDecorativeGlyphs: self.viewModel.state.widgetDecorativeGlyphsEnabled,
            )
        }

        var body: some View {
            let entry = self.snapshot
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    Text("Home Screen").font(DesignTokens.Typography.pageTitle)
                    Text("One example from your library. Widget size and colors can vary with your device and wallpaper.")
                        .font(.footnote)
                        .foregroundStyle(self.palette.textSecondary)
                    self.page(entry, family: .systemSmall, height: 170).frame(width: 170)
                    self.page(entry, family: .systemMedium, height: 170)
                    self.page(entry, family: .systemLarge, height: 360)
                    Text("Lock Screen").font(DesignTokens.Typography.pageTitle)
                    WidgetReadingView(entry: entry, family: .accessoryCircular)
                        .frame(width: 72, height: 72)
                        .background(self.palette.background, in: Circle())
                    WidgetReadingView(entry: entry, family: .accessoryRectangular)
                        .frame(width: 168, height: 76, alignment: .leading)
                    WidgetReadingView(entry: entry, family: .accessoryInline)
                        .lineLimit(1)
                }
                .foregroundStyle(self.palette.textPrimary)
                .frame(maxWidth: 362, alignment: .leading)
                .padding(DesignTokens.Spacing.md)
                .frame(maxWidth: .infinity)
            }
            .background(self.palette.groupedBG.ignoresSafeArea())
            .navigationTitle("Widget preview")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func page(_ entry: WidgetTimelineEntryData, family: WidgetFamily, height: CGFloat) -> some View {
            WidgetReadingView(entry: entry, family: family)
                .padding(DesignTokens.Spacing.md)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(self.palette.background, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.lg))
        }
    }
#endif
