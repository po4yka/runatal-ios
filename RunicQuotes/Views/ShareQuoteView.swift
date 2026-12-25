//
//  ShareQuoteView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

// MARK: - Share Card Style

/// Visual style for the share card image.
enum ShareCardStyle: String, Codable, CaseIterable, Identifiable {
    case light
    case dark

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        }
    }
}

/// The same choices are available from the reader and the export sheet.
struct QuoteCopyMenu: View {
    let runicText: String
    let latinText: String
    let author: String
    let script: RunicScript
    let presentationSource: RunicPresentationSource
    let evidenceTier: TranslationEvidenceTier?
    let primarySourceLabel: String?
    let warnings: [String]
    let isRunicRenderingAvailable: Bool
    let passageSource: String?

    private var canCopyRunes: Bool {
        self.isRunicRenderingAvailable && !self.runicText.isEmpty
    }

    var body: some View {
        Menu("Copy", systemImage: "doc.on.doc") {
            Button("Copy original") { self.copy(self.latinText) }
            if self.canCopyRunes {
                Button(self.script == .cirth ? "Copy runes (requires a Cirth font)" : "Copy runes") {
                    self.copy(self.runicText)
                }
            }
            Button(self.canCopyRunes && self.script == .cirth ? "Copy with source (requires a Cirth font)" : "Copy with source") {
                self.copy(self.textSharePayload)
            }
        }
        .accessibilityIdentifier("share_copy")
    }

    var textSharePayload: String {
        var lines = [self.latinText, "— \(self.author)"]
        if let passageSource, !passageSource.isEmpty, passageSource != self.author {
            lines.append(passageSource)
        }
        lines.append(self.script.displayName)
        lines.append(self.canCopyRunes ? self.runicText : "Runic rendering unavailable")
        lines.append(self.presentationSource.shareDisclosureTitle)
        if let evidenceTier {
            lines.append(self.presentationSource.evidenceLabel(evidenceTier))
        }
        if let primarySourceLabel {
            lines.append(primarySourceLabel)
        }
        lines.append(contentsOf: self.warnings)
        return lines.joined(separator: "\n")
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
            UIPasteboard.general.string = text
            UIAccessibility.post(notification: .announcement, argument: "Copied")
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #endif
        Haptics.trigger(.saveOrShare)
    }
}

struct ShareQuoteView: View {
    let runicText: String
    let latinText: String
    let author: String
    let script: RunicScript
    let font: RunicFont
    let presentationSource: RunicPresentationSource
    let evidenceTier: TranslationEvidenceTier?
    let primarySourceLabel: String?
    let warnings: [String]
    let isRunicRenderingAvailable: Bool

    let passageSource: String?

    @State private var chosenStyle: ShareCardStyle?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    #if canImport(UIKit)
        @State private var exportImage: UIImage?
        @State private var renderedCard: ShareCardContent?
        @State private var shareSheet: ShareSheet?
        @State private var isSavingImage = false
        @State private var savedCard: ShareCardContent?
        @State private var saveErrorMessage: String?
    #endif

    init(
        runicText: String,
        latinText: String,
        author: String,
        script: RunicScript,
        font: RunicFont,
        presentationSource: RunicPresentationSource = .storedTransliteration,
        evidenceTier: TranslationEvidenceTier? = nil,
        primarySourceLabel: String? = nil,
        warnings: [String] = [],
        isRunicRenderingAvailable: Bool = true,
        passageSource: String? = nil,
    ) {
        self.runicText = runicText
        self.latinText = latinText
        self.author = author
        self.script = script
        self.font = font
        self.presentationSource = presentationSource
        self.evidenceTier = evidenceTier
        self.primarySourceLabel = primarySourceLabel
        self.warnings = warnings
        self.isRunicRenderingAvailable = isRunicRenderingAvailable
        self.passageSource = passageSource
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private var cardStyle: ShareCardStyle {
        self.chosenStyle ?? (self.colorScheme == .dark ? .dark : .light)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Picker("Card style", selection: Binding(get: { self.cardStyle }, set: { self.chosenStyle = $0 })) {
                    ForEach(ShareCardStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("share_style")
                if self.script == .cirth, self.isRunicRenderingAvailable {
                    Text("Copied text needs a compatible font for Cirth. Share the image to preserve the runes.")
                        .font(.footnote)
                        .foregroundStyle(self.palette.textSecondary)
                }
                self.preview
            }
            .frame(maxWidth: 480)
            .padding(DesignTokens.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { self.actions }
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        .navigationTitle("Share")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { self.dismiss() }
                        .accessibilityIdentifier("share_done")
                }
            }
        #if canImport(UIKit)
            .task(id: self.card) {
                self.exportImage = self.card.exportImage(displayScale: self.displayScale)
                self.renderedCard = self.card
            }
            .sheet(item: self.$shareSheet) { sheet in
                ActivityViewControllerWrapper(activityItems: sheet.items)
            }
            .alert("Could not save the image", isPresented: Binding(
                get: { self.saveErrorMessage != nil },
                set: { if !$0 { self.saveErrorMessage = nil } },
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(self.saveErrorMessage ?? "")
            }
        #endif
    }

    private var card: ShareCardContent {
        ShareCardContent(
            runicText: self.runicText, latinText: self.latinText, author: self.author,
            script: self.script, font: self.font, warnings: self.warnings,
            isRunicRenderingAvailable: self.isRunicRenderingAvailable,
            style: self.cardStyle, presentationSource: self.presentationSource,
            evidenceTier: self.evidenceTier, primarySourceLabel: self.primarySourceLabel,
            passageSource: self.passageSource, theme: self.runicTheme,
        )
    }

    private var copyMenu: QuoteCopyMenu {
        QuoteCopyMenu(
            runicText: self.runicText, latinText: self.latinText, author: self.author,
            script: self.script, presentationSource: self.presentationSource,
            evidenceTier: self.evidenceTier, primarySourceLabel: self.primarySourceLabel,
            warnings: self.warnings, isRunicRenderingAvailable: self.isRunicRenderingAvailable,
            passageSource: self.passageSource,
        )
    }

    @ViewBuilder
    private var preview: some View {
        #if canImport(UIKit)
            if self.renderedCard != self.card {
                ProgressView("Preparing image")
            } else if let exportImage {
                Image(uiImage: exportImage)
                    .resizable()
                    .scaledToFit()
                    .overlay(Rectangle().strokeBorder(self.palette.separator, lineWidth: 1))
                    .accessibilityLabel(self.copyMenu.textSharePayload)
                    .accessibilityIdentifier("share_preview")
                if self.dynamicTypeSize.isAccessibilitySize {
                    DisclosureGroup("Read at text size") { self.card }
                }
            } else {
                Text("The image is unavailable. You can share the full text with its source.")
                    .font(.callout)
                    .foregroundStyle(self.palette.textPrimary)
                self.card
            }
        #else
            self.card
        #endif
    }

    private var actions: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Divider()
            #if canImport(UIKit)
                if self.savedCard == self.card {
                    Text("Saved to Photos")
                        .font(.footnote)
                        .foregroundStyle(self.palette.textSecondary)
                }
            #endif
            ViewThatFits(in: .horizontal) {
                self.buttons.fixedSize(horizontal: true, vertical: false)
                self.buttons.labelStyle(.iconOnly)
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.bottom, DesignTokens.Spacing.xs)
        }
        .frame(maxWidth: .infinity)
        .background(self.palette.background)
    }

    private var buttons: some View {
        HStack(spacing: DesignTokens.Spacing.xl) {
            self.copyMenu.frame(minWidth: 44, minHeight: 44)
            #if canImport(UIKit)
                if let exportImage {
                    Button("Save", systemImage: "square.and.arrow.down") { self.saveImage(exportImage) }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Save to Photos")
                        .accessibilityIdentifier("share_save")
                        .disabled(self.isSavingImage || self.renderedCard != self.card)
                }
                Button(self.exportImage == nil ? "Share text" : "Share", systemImage: "square.and.arrow.up") {
                    if let exportImage {
                        self.shareSheet = ShareSheet(items: [exportImage])
                    } else {
                        self.shareSheet = ShareSheet(items: [self.copyMenu.textSharePayload])
                    }
                }
                .fontWeight(.semibold)
                .frame(minWidth: 44, minHeight: 44)
                .disabled(self.renderedCard != self.card)
                .accessibilityIdentifier("share_action")
            #else
                ShareLink(item: self.copyMenu.textSharePayload)
            #endif
        }
    }

    #if canImport(UIKit)
        private func saveImage(_ image: UIImage) {
            guard !self.isSavingImage else { return }
            guard let imageData = image.pngData() else {
                self.saveErrorMessage = PhotoLibraryImageSaveError.renderingFailed.localizedDescription
                return
            }
            let saved = self.card
            self.isSavingImage = true
            self.savedCard = nil
            Task {
                defer { self.isSavingImage = false }
                do {
                    try await PhotoLibraryImageSaver().save(imageData)
                    Haptics.trigger(.saveOrShare)
                    self.savedCard = saved
                    UIAccessibility.post(notification: .announcement, argument: "Saved to Photos")
                } catch {
                    self.saveErrorMessage = error.localizedDescription
                }
            }
        }
    #endif
}

#if canImport(UIKit)
    private struct ShareSheet: Identifiable {
        let id = UUID()
        let items: [Any]
    }

    private struct ActivityViewControllerWrapper: UIViewControllerRepresentable {
        let activityItems: [Any]

        func makeUIViewController(context: Context) -> UIActivityViewController {
            UIActivityViewController(activityItems: self.activityItems, applicationActivities: nil)
        }

        func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
    }
#endif

// MARK: - Preview

#Preview("Dark Card") {
    NavigationStack {
        ShareQuoteView(
            runicText: "\u{16BE}\u{16A9}\u{16CF} \u{16A8}\u{16DA}\u{16DA} \u{16CF}\u{16BA}\u{16A9}\u{16CB}\u{16A2} \u{16E5}\u{16BA}\u{16A9} \u{16E5}\u{16A8}\u{16BE}\u{16DE}\u{16A2}\u{16B1} \u{16A8}\u{16B1}\u{16A2} \u{16DA}",
            latinText: "Not all those who wander are lost.",
            author: "J.R.R. Tolkien",
            script: .elder,
            font: .noto,
        )
    }
}
