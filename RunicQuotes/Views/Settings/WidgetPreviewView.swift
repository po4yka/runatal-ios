//
//  WidgetPreviewView.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

#if os(iOS)
    import SwiftUI
    import WidgetKit

    /// Show the same SwiftUI content as the extension using one real passage for all sizes.
    struct WidgetPreviewView: View {
        @ObservedObject var viewModel: SettingsViewModel
        @State private var previewID = UUID()
        @EnvironmentObject private var appearance: ReadingAppearanceController
        @Environment(\.colorScheme) private var scheme
        @Environment(\.runicTheme) private var theme
        private var palette: AppThemePalette { .themed(self.theme, for: self.scheme) }

        private var snapshot: WidgetTimelineEntryData {
            let collection = self.viewModel.state.selectedCollection
            let record = self.appearance.example(in: collection, includesPersonal: self.viewModel.state.widgetIncludesPersonal)
            let quote = record.map { QuoteData(from: $0, presentation: self.appearance.presentation(for: $0), script: self.appearance.script) }
            return WidgetTimelineEntryData(
                status: quote == nil ? .emptyLibrary : .preview,
                collection: collection,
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
                    Text("Home Screen")
                        .font(DesignTokens.Typography.pageTitle)
                        .accessibilityAddTraits(.isHeader)
                    Group {
                        if entry.status == .emptyLibrary {
                            Text("Choose another collection in Runatal to preview a passage.")
                        } else {
                            Text("Example from \(entry.collection.displayName). Size and colors vary with your device and wallpaper.")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(self.palette.textSecondary)
                    if let quote = entry.quote {
                        let passage = WidgetPassage(entry: entry, quote: quote)
                        Text("\(entry.script.displayName) · \(passage.disclosure)")
                            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                    self.example("Small") {
                        self.page(entry, family: .systemSmall, height: 170).frame(width: 170)
                    }
                    self.example("Medium") {
                        self.page(entry, family: .systemMedium, height: 170)
                    }
                    self.example("Large") {
                        self.page(entry, family: .systemLarge, height: 360)
                    }
                    Text("Lock Screen")
                        .font(DesignTokens.Typography.pageTitle)
                        .accessibilityAddTraits(.isHeader)
                    self.example("Circular") {
                        WidgetReadingView(entry: entry, family: .accessoryCircular)
                            .frame(width: 72, height: 72)
                            .background(self.palette.background, in: Circle())
                    }
                    self.example("Rectangular") {
                        WidgetReadingView(entry: entry, family: .accessoryRectangular)
                            .frame(width: 168, height: 76, alignment: .leading)
                    }
                    self.example("Inline") {
                        WidgetReadingView(entry: entry, family: .accessoryInline)
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(self.palette.textPrimary)
                .frame(maxWidth: 362, alignment: .leading)
                .padding(DesignTokens.Spacing.md)
                .frame(maxWidth: .infinity)
            }
            .background(self.palette.groupedBG.ignoresSafeArea())
            .navigationTitle("Widget preview")
            .onAppear { self.appearance.showPreview(self.previewID) }
            .onDisappear { self.appearance.hidePreview(self.previewID) }
            .navigationBarTitleDisplayMode(.inline)
        }

        private func example(_ name: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                content().clipped()
            }
        }

        private func page(_ entry: WidgetTimelineEntryData, family: WidgetFamily, height: CGFloat) -> some View {
            WidgetReadingView(entry: entry, family: family, isAppPreview: true)
                .padding(DesignTokens.Spacing.md)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(self.palette.background, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.lg))
        }
    }
#endif
